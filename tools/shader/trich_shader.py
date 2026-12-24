"""Trích mọi shader Direct3D 9 đã biên dịch từ gói game của bạn (.vpo/.fpo) và từ trong DARKSOULS.exe.

  python -I trich_shader.py <thư mục ra>

Ghi mỗi shader khác nhau một lần: <16 ký tự SHA-256>.vso / .pso, và danh_sach.tsv
(hash, loại, số byte, số lần gặp, các tên). Đây là nội dung của game: chỉ để trên máy bạn, không đưa lên git.
"""
import collections
import hashlib
import os
import struct
import sys
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import dsgoi  # noqa: E402

sys.stdout.reconfigure(encoding="utf-8")


def la_shader(d):
    """'vs' / 'ps' nếu d là mã shader D3D9 (từ khoá phiên bản ... 0x0000FFFF), không thì None."""
    if len(d) < 8 or len(d) % 4:
        return None
    v = struct.unpack_from("<I", d)[0]
    if v >> 16 not in (0xFFFE, 0xFFFF) or not 1 <= (v >> 8 & 0xFF) <= 3:
        return None
    if struct.unpack_from("<I", d, len(d) - 4)[0] != 0x0000FFFF:
        return None
    return "vs" if v >> 16 == 0xFFFE else "ps"


def mot_file(a):
    game, n, sz, o = a
    with open(os.path.join(game, f"dvdbnd{n}.bdt"), "rb") as f:
        f.seek(o)
        b = f.read(sz)
    # Texture và gói tách đôi không chứa shader: bỏ qua cho nhanh.
    if b[:4] not in (b"DCX\0", b"BND3"):
        return []
    out = []
    for ten, d in dsgoi.duyet(b):
        duoi = ten.lower().rsplit(".", 1)[-1]
        loai = la_shader(d)
        if duoi in ("vpo", "fpo") and not loai:
            # Có phần đệm sau dấu kết thúc: cắt tới dấu kết thúc cuối cùng.
            k = d.rfind(b"\xff\xff\0\0")
            loai = la_shader(d[:k + 4]) if k > 0 else None
            if not loai:
                raise ValueError(f"{ten}: đuôi shader nhưng không đọc được")
            d = d[:k + 4]
        if loai:
            out.append((loai, ten.split("|")[-1], bytes(d)))
    return out


def trong_exe(d):
    """Shader model 3 nằm thẳng trong exe: đi theo độ dài từng lệnh từ từ khoá phiên bản tới 0x0000FFFF."""
    out = []
    for dau, loai in ((b"\0\x03\xfe\xff", "vs"), (b"\0\x03\xff\xff", "ps")):
        i = d.find(dau)
        while i >= 0:
            j, so = i + 4, 0
            while j + 4 <= len(d) and j - i < 65536:
                t = struct.unpack_from("<I", d, j)[0]
                j += 4
                if t == 0x0000FFFF:
                    if so >= 2:
                        out.append((loai, f"exe+{i:X}", bytes(d[i:j])))
                    break
                ma = t & 0xFFFF
                if ma == 0xFFFE:  # chú thích
                    j += (t >> 16 & 0x7FFF) * 4
                elif ma <= 0x60 and not t >> 28 & 0xF:
                    j += (t >> 24 & 0xF) * 4
                    so += 1
                else:
                    break
            i = d.find(dau, i + 1)
    return out


def main():
    ra = sys.argv[1]
    os.makedirs(ra, exist_ok=True)
    game = dsgoi.thu_muc_game()
    viec = [(game, n, sz, o) for n in range(4) for _, sz, o in dsgoi.muc_luc(game, n)]
    gom, dem, ten = {}, collections.Counter(), collections.defaultdict(set)
    tong = 0
    with ProcessPoolExecutor(6) as ex:
        for kq in ex.map(mot_file, viec, chunksize=32):
            for loai, t, d in kq:
                tong += 1
                h = hashlib.sha256(d).hexdigest()[:16]
                gom[h] = (loai, d)
                dem[h] += 1
                ten[h].add(t)
    with open(os.path.join(game, "DARKSOULS.exe"), "rb") as f:
        exe = trong_exe(f.read())
    print(f"Trong exe: {', '.join(f'{l} {t} ({len(d)} byte)' for l, t, d in exe) or 'không có'}")
    for loai, t, d in exe:
        tong += 1
        h = hashlib.sha256(d).hexdigest()[:16]
        gom[h] = (loai, d)
        dem[h] += 1
        ten[h].add(t)
    for h, (loai, d) in gom.items():
        with open(os.path.join(ra, f"{h}.{loai[0]}so"), "wb") as f:
            f.write(d)
    with open(os.path.join(ra, "danh_sach.tsv"), "w", encoding="utf-8", newline="\n") as f:
        f.write("hash\tloai\tbyte\tso_lan\tten\n")
        for h in sorted(gom, key=lambda h: (gom[h][0], sorted(ten[h])[0])):
            f.write(f"{h}\t{gom[h][0]}\t{len(gom[h][1])}\t{dem[h]}\t{' ; '.join(sorted(ten[h]))}\n")
    vs = sum(1 for l, _ in gom.values() if l == "vs")
    print(f"Gặp {tong} shader, {len(gom)} khác nhau ({vs} vertex, {len(gom) - vs} pixel), "
          f"{sum(len(d) for _, d in gom.values()) / 1e6:.1f} MB -> {ra}")


if __name__ == "__main__":
    main()
