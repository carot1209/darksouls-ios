"""Lọc điểm vào giả trước khi dịch mã.

recomp_lift coi mọi dword trong .rdata/.data (và mọi hằng số trong mã) trỏ vào .text là một hàm có thể có.
Exe này không có bảng relocation, nên nhiều "con trỏ" chỉ là chữ UTF-16 (hai ký tự = 0x00XX00YY), số thực,
hay số nguyên tình cờ rơi vào .text. Mỗi điểm vào giả kéo theo cả phần còn lại của hàm nó rơi vào.

  python -I loc_diem_vao.py <DARKSOULS.exe> <diem_vao.tsv từ do_ham.sh> <file ra>

Quy tắc, chỉ xét điểm vào "yếu" (không ai gọi trực tiếp):
  giữ  nếu bảng ngoại lệ của trình biên dịch nhắc tới nó: unwind/catch của C++, filter/handler của SEH,
       handler trong bảng SafeSEH (bảng này chứa địa chỉ tương đối, đọc thẳng như con trỏ là sai);
  giữ  nếu bảng xử lý số đặc biệt của các hàm toán học trong thư viện C (fmod, atan2, exp...) nhắc tới nó: các
       nhánh này nằm giữa dãy lệnh, và chỉ chạy khi gặp 0, vô cực hay NaN;
  giữ  nếu là điểm tiếp tục sau catch: khối catch trả nó về bằng `mov eax, X; ret`, và X nằm giữa hàm;
  giữ  nếu một lệnh ở ngay gần đó lấy địa chỉ của nó: nhãn trong cùng hàm, như nơi RtlUnwind quay về;
  giữ  nếu nó đứng ở chỗ một hàm có thể bắt đầu, và có con trỏ dữ liệu hay hằng số trong mã trỏ tới: ngay sau
       phần đệm (int3, nop), ret, jmp (cả jmp thanh ghi) hay bảng nhảy của hàm trước; hoặc căn 16 và mở đầu
       bằng push ebp; mov ebp, esp;
  bỏ   các trường hợp còn lại: dữ liệu hay hằng số tình cờ trỏ vào giữa một dãy lệnh.
File ra là danh sách VA bị bỏ, dùng cho `recomp_lift --not-code`.
"""
import collections
import struct
import sys

sys.stdout.reconfigure(encoding="utf-8")
U = struct.unpack_from


class Exe:
    def __init__(self, duong_dan):
        b = open(duong_dan, "rb").read()
        pe = U("<I", b, 0x3C)[0]
        n = U("<H", b, pe + 6)[0]
        opt = pe + 24
        self.base = U("<I", b, opt + 28)[0]
        nap = U("<I", b, opt + 96 + 8 * 10)[0]  # thư mục load config
        self.d = bytearray(U("<I", b, opt + 56)[0])
        self.muc = {}
        p = opt + U("<H", b, pe + 20)[0]
        for _ in range(n):
            ten = b[p:p + 8].rstrip(b"\0").decode()
            vs, va, rs, ro = U("<IIII", b, p + 8)
            self.d[va:va + min(rs, vs)] = b[ro:ro + min(rs, vs)]
            self.muc[ten] = (self.base + va, self.base + va + vs)
            p += 40
        self.ma = self.muc[".text"]
        self.d = bytes(self.d)
        # SEHandlerTable, SEHandlerCount: danh sách RVA của các handler SEH.
        t, n = U("<II", self.d, nap + 0x40) if nap else (0, 0)
        self.safeseh = (t, t + 4 * n)

    def u32(self, va):
        return U("<I", self.d, va - self.base)[0]

    def i32(self, va):
        return U("<i", self.d, va - self.base)[0]

    def byte(self, va, n):
        return self.d[va - self.base:va - self.base + n]

    def trong_ma(self, va):
        return self.ma[0] <= va < self.ma[1]

    def trong_du_lieu(self, va, n=4):
        return any(lo <= va and va + n <= hi for t, (lo, hi) in self.muc.items() if t in (".rdata", ".data"))


def bang_cpp(x):
    """Mọi khối dọn dẹp và khối catch mà các FuncInfo của trình biên dịch C++ nhắc tới."""
    ra, so_bang = {}, 0
    for t in (".rdata", ".data"):
        lo, hi = x.muc[t]
        for a in range(lo, hi - 36, 4):
            if x.u32(a) not in (0x19930520, 0x19930521, 0x19930522):
                continue
            mx, um, nt, tm = x.i32(a + 4), x.u32(a + 8), x.i32(a + 12), x.u32(a + 16)
            if not (0 <= mx < 5000 and 0 <= nt < 1000):
                continue
            if mx and not x.trong_du_lieu(um, 8 * mx) or nt and not x.trong_du_lieu(tm, 20 * nt):
                continue
            so_bang += 1
            for i in range(mx):
                f = x.u32(um + 8 * i + 4)
                if x.trong_ma(f):
                    ra[f] = "unwind"
            for i in range(nt):
                nc, ha = x.i32(tm + 20 * i + 12), x.u32(tm + 20 * i + 16)
                if 0 < nc < 100 and x.trong_du_lieu(ha, 16 * nc):
                    for k in range(nc):
                        f = x.u32(ha + 16 * k + 12)
                        if x.trong_ma(f):
                            ra[f] = "catch"
    return ra, so_bang


def bang_seh(x):
    """Filter và handler trong các scope table của SEH.

    Hai kiểu hàm dùng SEH trong exe: `push bảng; push handler; mov eax, fs:[0]` (dựng khung tại chỗ)
    và `push cỡ; push bảng; call __SEH_prolog4`.
    """
    lo, hi = x.ma
    d, g = x.d, lo - x.base
    ma = d[g:g + hi - lo]
    bang = set()
    i = ma.find(b"\x64\xa1\0\0\0\0")  # mov eax, fs:[0]
    while i >= 0:
        # hai lệnh push imm32 ngay trước đó
        if i >= 10 and ma[i - 5] == 0x68 and ma[i - 10] == 0x68:
            t = U("<I", ma, i - 9)[0]
            if x.trong_du_lieu(t, 12):
                bang.add(t)
        i = ma.find(b"\x64\xa1\0\0\0\0", i + 1)
    prolog = set()
    i = ma.find(b"\x64\xff\x35\0\0\0\0")  # push dword ptr fs:[0]; __SEH_prolog4 mở đầu bằng push handler rồi lệnh này
    while i >= 0:
        if i >= 5 and ma[i - 5] == 0x68:
            prolog.add(lo + i - 5)
        i = ma.find(b"\x64\xff\x35\0\0\0\0", i + 1)
    i = ma.find(b"\xe8")
    while i >= 0 and i + 5 <= len(ma):
        if (lo + i + 5 + U("<i", ma, i + 1)[0]) & 0xFFFFFFFF in prolog and i >= 5 and ma[i - 5] == 0x68:
            t = U("<I", ma, i - 4)[0]
            if x.trong_du_lieu(t, 12):
                bang.add(t)
        i = ma.find(b"\xe8", i + 1)
    ra = {}
    for t in bang:
        # Bản 4 có 4 dword cookie ở đầu (cookie offset là -2 hoặc số âm/dương nhỏ), bản 3 thì không.
        for dau in (t + 16, t):
            muc, a, ok = [], dau, True
            for k in range(64):
                if not x.trong_du_lieu(a, 12):
                    break
                cha, loc, xu = x.i32(a), x.u32(a + 4), x.u32(a + 8)
                if not (-2 <= cha < k and (loc == 0 or x.trong_ma(loc)) and x.trong_ma(xu)):
                    break
                muc += [(loc, "seh-filter")] if loc else []
                muc.append((xu, "seh-handler" if loc else "seh-finally"))
                a += 12
            if muc:
                ra.update(dict(muc))
                break
    return ra, len(bang), len(prolog)


def bang_toan(x):
    """Bảng của các hàm toán học x87 trong thư viện C: 1 byte độ dài tên, tên (12 byte), số đối số, mã hàm, 0,
    rồi 4 (một đối số) hoặc 16 (hai đối số) địa chỉ xử lý theo loại số. Bảng có thể không căn 4 byte.
    Trả về {địa chỉ: (tên, địa chỉ của ô)}."""
    ra = {}
    lo, hi = x.muc[".data"]
    d = x.byte(lo, hi - lo)
    for i in range(len(d) - 80):
        n = d[i]
        if not (2 <= n <= 12 and d[i + 13] in (1, 2) and d[i + 15] == 0):
            continue
        ten = d[i + 1:i + 1 + n]
        if any(d[i + 1 + n:i + 13]) or not all(48 <= c <= 57 or 95 <= c <= 122 for c in ten):
            continue
        o = U(f"<{4 ** d[i + 13]}I", d, i + 16)
        if all(x.trong_ma(v) for v in o):
            for k, v in enumerate(o):
                ra.setdefault(v, (ten.decode(), lo + i + 16 + 4 * k))
    return ra


def sau_bang(x, va):
    """va đứng ngay sau bảng nhảy (dword trỏ vào mã ở gần) hoặc bảng chỉ số byte của hàm trước."""
    def o_bang(a):
        return x.trong_ma(x.u32(a)) and abs(x.u32(a) - a) < 0x10000

    def chi_so(a):  # chỉ số của các nhánh switch: những byte nhỏ
        return max(x.byte(a, 4)) < 0x40

    return o_bang(va - 4) and not o_bang(va) or va % 16 == 0 and chi_so(va - 4) and not chi_so(va)


def con_tro(x):
    """Mọi dword căn 4 trong .rdata/.data trỏ vào .text, trừ các ô của bảng SafeSEH."""
    ra = set()
    for t in (".rdata", ".data"):
        lo, hi = x.muc[t]
        n = (hi - lo) // 4
        for i, v in enumerate(U(f"<{n}I", x.d, lo - x.base)):
            if x.ma[0] <= v < x.ma[1] and not x.safeseh[0] <= lo + 4 * i < x.safeseh[1]:
                ra.add(v)
    return ra


def hang_so(x, can):
    """Nơi trong .text có 4 byte bằng một địa chỉ thuộc `can`: {địa chỉ: [nơi, ...]}."""
    lo, hi = x.ma
    ra = {}
    for o in range(4):
        n = (hi - lo - o) // 4
        for i, v in enumerate(U(f"<{n}I", x.d, lo - x.base + o)):
            if v in can:
                ra.setdefault(v, []).append(lo + o + 4 * i)
    return ra


def dau_ham(x, va):
    """Một hàm có thể bắt đầu ở va: sau phần đệm, ret, lệnh jmp, bảng nhảy; hay căn 16 và mở đầu kiểu có khung."""
    if va == x.ma[0]:
        return True
    p = x.byte(va - 8, 8)
    return (p[7] in (0xCC, 0x90, 0xC3) or p[5] == 0xC2 or p[3] == 0xE9 or p[6] == 0xEB
            or p[6] == 0xFF and 0xE0 <= p[7] <= 0xE7  # jmp thanh ghi
            or p[5] == 0xFF and 0x60 <= p[6] <= 0x67  # jmp [thanh ghi + 8 bit]
            or p[2] == 0xFF and 0xA0 <= p[3] <= 0xA7  # jmp [thanh ghi + 32 bit]
            or p[2:4] == b"\xff\x25"
            or p[1:3] == b"\xff\x24"
            or va % 16 == 0 and x.byte(va, 3) == b"\x55\x8b\xec"
            or sau_bang(x, va))


def main():
    exe, ds, ra = sys.argv[1:4]
    x = Exe(exe)
    cpp, n_cpp = bang_cpp(x)
    seh, n_seh, n_pro = bang_seh(x)
    eh = {**cpp, **seh}
    eh |= {x.base + x.u32(a): "safeseh" for a in range(*x.safeseh, 4)}
    toan = bang_toan(x)
    dong = [l.rstrip("\n").split("\t") for l in open(ds, encoding="utf-8")][1:]
    tro, trong_lenh = con_tro(x), hang_so(x, {int(c[0], 16) for c in dong if c[1] == "w"})
    dem = collections.defaultdict(lambda: [0, 0])
    bo = []
    for c in dong:
        va = int(c[0], 16)
        if not x.trong_ma(va):  # các module FMOD: có bảng relocation, không cần lọc
            continue
        n = int(c[3])
        if c[1] == "s":
            k = "chắc: có lệnh gọi trực tiếp"
        elif va in eh:
            k = "giữ: bảng ngoại lệ (" + eh[va].split("-")[0] + ")"
        elif va in toan:
            k = "giữ: bảng hàm toán học"
        elif any(x.byte(a - 1, 1) == b"\xb8" and x.byte(a + 4, 1) == b"\xc3" for a in trong_lenh.get(va, ())):
            k = "giữ: điểm tiếp tục sau catch"
        elif c[2] == "c" and any(abs(a - va) < 0x100 for a in trong_lenh.get(va, ())):
            k = "giữ: nhãn được lấy địa chỉ ngay gần"
        elif not dau_ham(x, va):
            k = "BỎ: giữa dãy lệnh"
            bo.append(va)
        elif va in tro or va in trong_lenh:
            k = "giữ: đứng ở đầu hàm"
        else:
            k = "BỎ: chỉ trùng số trong bảng SafeSEH"
            bo.append(va)
        dem[k][0] += 1
        dem[k][1] += n
    for k, (n, l) in sorted(dem.items(), key=lambda e: -e[1][1]):
        print(f"  {k:36s} {n:7,d} điểm vào {l:11,d} lệnh")
    with open(ra, "w", encoding="utf-8", newline="\n") as f:
        f.write("# VA không phải mã, bỏ khỏi phép dò con trỏ (loc_diem_vao.py)\n")
        f.writelines(f"{v:08X}\n" for v in sorted(bo))
    # recomp_lift chỉ dò con trỏ căn 4: ô nào nằm lệch thì phải khai bằng `entry` trong manifest.
    co = {int(c[0], 16) for c in dong}
    lech = {v: t for v, t in toan.items() if v not in co}
    if lech:
        print("THIẾU trong danh sách điểm vào, hãy thêm vào manifest:")
        for v, (ten, o) in sorted(lech.items()):
            print(f"entry {v:08X}  # {ten}, ô {o:08X}")
    tat = sorted(eh)
    print(f"Ghi {len(bo)} địa chỉ -> {ra}. Khối ngoại lệ đứng giữa dãy lệnh (nhờ bảng mà được giữ): "
          f"{sum(1 for v in tat if not dau_ham(x, v))}")


if __name__ == "__main__":
    main()
