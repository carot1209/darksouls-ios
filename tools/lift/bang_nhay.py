"""Tìm bảng của mọi lệnh `jmp [thanh ghi*4 + T]` trong exe, ghi jumptables.tsv cho recomp_lift.

  python -I bang_nhay.py <DARKSOULS.exe> <jumptables.tsv ra>

recomp_lift tự nhận ra phần lớn các bảng nhờ lệnh so sánh chỉ số ngay trước đó, nhưng sót những bảng mà phép
so sánh ở xa, hoặc chỉ số đã được che bằng AND (memcpy, memmove, printf của thư viện C...). Bảng nào sót thì
lệnh nhảy bị coi là gọi hàm, và game dừng khi chạy tới. Mã sinh ra chỉ cần tập đích, nên ở đây đọc mọi dword liên
tiếp quanh T trỏ vào mã ở gần, và dừng ở chỗ bảng khác bắt đầu.
"""
import collections
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from loc_diem_vao import Exe  # noqa: E402

sys.stdout.reconfigure(encoding="utf-8")
GAN = 0x10000  # nhánh switch nằm cùng hàm với lệnh nhảy


def main():
    x = Exe(sys.argv[1])
    lo, hi = x.ma
    ma = x.byte(lo, hi - lo)
    # FF /4, SIB: tỉ lệ 4, không có thanh ghi gốc, chỉ số khác esp.
    noi = {}
    for m in re.finditer(rb"\xff\x24[\x85\x8d\x95\x9d\xad\xb5\xbd]", ma):
        t = struct.unpack_from("<I", ma, m.start() + 3)[0]
        if lo <= t < hi and abs(t - lo - m.start()) < GAN:
            noi[lo + m.start()] = t
    dau_bang = set(noi.values())

    def gan(a, j):
        return lo <= a < hi - 4 and lo <= x.u32(a) < hi and abs(x.u32(a) - j) < GAN

    ra, dem = [], collections.Counter()
    for j, t in sorted(noi.items()):
        a = t if gan(t, j) else t + 4  # chỉ số bắt đầu từ 1: ô 0 không thuộc bảng
        dich = []
        while gan(a, j) and (a == t or a not in dau_bang):
            dich.append(x.u32(a))
            a += 4
        xuoi = len(dich)
        # Chỉ số âm (sao chép ngược trong memcpy/memmove): bảng nằm trước T.
        if xuoi <= 1:
            a = t - 4
            while gan(a, j):
                dich.append(x.u32(a))
                a -= 4
        # Số ô theo phép so sánh gần nhất phía trước: cmp r, N; ja/jae  hoặc and r, 3.
        truoc = ma[j - lo - 40:j - lo]
        n = None
        for m in re.finditer(rb"\x83[\xf8-\xff](.)(?:\x0f\x87|\x77)|\x3d(....)(?:\x0f\x87|\x77)"
                             rb"|\x81[\xf8-\xff](....)(?:\x0f\x87|\x77)|\x83[\xe0-\xe7]\x03", truoc, re.S):
            b = m.group(1) or m.group(2) or m.group(3)
            n = int.from_bytes(b, "little") + 1 if b else 4
            sau = m.end()
        # switch hai tầng: movzx r, byte ptr [r + bảng chỉ số]; số ô = chỉ số lớn nhất + 1.
        m = n and re.search(rb"\x0f\xb6[\x80-\xbf](....)", truoc[sau:], re.S)
        if m and lo <= struct.unpack("<I", m.group(1))[0] < hi:
            n = max(x.byte(struct.unpack("<I", m.group(1))[0], n)) + 1
        k = ("KHÔNG CÓ ĐÍCH" if not dich else "không thấy so sánh" if n is None
             else "khớp so sánh" if xuoi == n else "dài hơn so sánh" if len(dich) > n else "NGẮN HƠN so sánh")
        dem[k] += 1
        if k.isupper() or k.startswith("NGẮN"):
            print(f"  {j:08X} bảng {t:08X}: {k} (xuôi {xuoi}, cả hai chiều {len(dich)}, so sánh {n})")
        ra.append((j, sorted(set(dich))))
    # Kiểu khác: mov r, [r*4 + T]; jmp r
    khac = [lo + m.start() for m in re.finditer(rb"\x8b[\x04\x0c\x14\x1c\x34\x3c][\x85\x8d\x95\x9d\xb5\xbd](....)\xff[\xe0-\xe7]", ma, re.S)
            if lo <= struct.unpack("<I", m.group(1))[0] < hi]
    print(f"{len(ra)} lệnh nhảy theo bảng, {sum(len(d) for _, d in ra)} đích;", dict(dem), f"; kiểu mov+jmp: {len(khac)}")
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
        f.write("jmp\ttargets\n")
        f.writelines(f"{j:08X}\t{','.join(f'{d:08X}' for d in ds)}\n" for j, ds in ra if ds)


if __name__ == "__main__":
    main()
