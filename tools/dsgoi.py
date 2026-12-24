"""Đọc các gói dữ liệu của Dark Souls: Prepare to Die Edition (PC). Chỉ đọc, không ghi vào file game.

dvdbndN.bhd5 (mục lục, theo hash của đường dẫn) + dvdbndN.bdt (dữ liệu)
  DCX   : một file nén zlib
  BND3  : nhiều file có tên trong một file
  BHF3 + BDF3 : như BND3 nhưng mục lục và dữ liệu nằm ở hai file riêng
  TPF   : một hay nhiều texture DDS

Mọi hàm đều báo lỗi khi gặp thứ không hiểu, không bỏ qua im lặng.
"""
import os
import struct
import zlib

U = struct.unpack_from

# Thư mục game: biến môi trường DS_GAME, không thì dòng đầu của file duong_dan_game.txt đặt cạnh thư mục repo.
FILE_DUONG_DAN = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "duong_dan_game.txt"))


def thu_muc_game():
    g = os.environ.get("DS_GAME", "")
    if not g and os.path.isfile(FILE_DUONG_DAN):
        g = open(FILE_DUONG_DAN, encoding="utf-8").readline().strip()
    if not os.path.isfile(os.path.join(g, "DARKSOULS.exe")):
        raise SystemExit(f"Không thấy DARKSOULS.exe trong {g!r}. Đặt biến DS_GAME, hoặc ghi đường dẫn vào {FILE_DUONG_DAN}.")
    return g


def hash_duong_dan(p):
    """Hash 32-bit mà game dùng để tra đường dẫn trong bhd5: chữ thường, dấu /, h = h*37 + c."""
    h = 0
    for c in p.lower().replace("\\", "/"):
        h = (h * 37 + ord(c)) & 0xFFFFFFFF
    return h


def muc_luc(game, n):
    """[(hash, kích thước, vị trí)] của dvdbnd<n>, theo thứ tự vị trí."""
    h = open(os.path.join(game, f"dvdbnd{n}.bhd5"), "rb").read()
    if h[:4] != b"BHD5":
        raise ValueError(f"dvdbnd{n}.bhd5: không phải BHD5")
    so_o, vt = U("<II", h, 0x10)
    out = []
    for i in range(so_o):
        c, o = U("<II", h, vt + 8 * i)
        out += [U("<IIQ", h, o + 16 * j) for j in range(c)]
    out.sort(key=lambda e: e[2])
    return out


def giai_dcx(b):
    """Nội dung của một file DCX (chỉ gặp kiểu DFLT trong bản PC)."""
    if b[:4] != b"DCX\0" or b[0x18:0x1C] != b"DCS\0" or b[0x24:0x28] != b"DCP\0":
        raise ValueError("DCX: đầu file lạ")
    if b[0x28:0x2C] != b"DFLT":
        raise ValueError(f"DCX: kiểu nén {bytes(b[0x28:0x2C])!r}")
    ra, nen = U(">II", b, 0x1C)
    dca = b.index(b"DCA\0", 0x2C, 0x100)
    dau = dca + U(">I", b, dca + 4)[0]
    x = zlib.decompress(bytes(b[dau:dau + nen]))
    if len(x) != ra:
        raise ValueError(f"DCX: giải nén ra {len(x)}, đầu file ghi {ra}")
    return x


def dai_dcx(b, i=0):
    """Số byte mà file DCX bắt đầu ở b[i] chiếm."""
    dca = b.index(b"DCA\0", i + 0x2C, i + 0x100)
    return dca - i + U(">I", b, dca + 4)[0] + U(">I", b, i + 0x20)[0]


def _muc(b, p, e, f, co_tep):
    """Một mục của BND3/BHF3: (cờ, kích thước, vị trí, id, tên, vị trí mục sau)."""
    co, sz, o = b[p], *U(e + "II", b, p + 4)
    q = p + 12
    i = -1
    if f & 0x40:
        i = U(e + "I", b, q)[0]
        q += 4
    ten = ""
    if f & 0x30:
        t = U(e + "I", b, q)[0]
        q += 4
        ten = b[t:b.index(b"\0", t)].decode("shift-jis")
    if f & 0x04:
        q += 4  # kích thước sau giải nén
    return co, sz, o, i, ten, q


def doc_bnd3(b):
    """[(tên, id, dữ liệu)] của một BND3."""
    if b[:4] != b"BND3":
        raise ValueError("không phải BND3")
    f, e = b[0xC], ">" if b[0xD] else "<"
    n, p = U(e + "I", b, 0x10)[0], 0x20
    out = []
    for _ in range(n):
        co, sz, o, i, ten, p = _muc(b, p, e, f, True)
        d = b[o:o + sz]
        if len(d) != sz:
            raise ValueError(f"BND3: {ten} vượt quá cuối file")
        if co & 0x80:  # nén riêng từng mục
            d = giai_dcx(d) if d[:4] == b"DCX\0" else zlib.decompress(d)
        out.append((ten, i, d))
    return out


def doc_bhf3(b):
    """[(tên, id, vị trí trong bdt, kích thước)] của một BHF3."""
    if b[:4] != b"BHF3":
        raise ValueError("không phải BHF3")
    f, e = b[0xC], ">" if b[0xD] else "<"
    n, p = U(e + "I", b, 0x10)[0], 0x20
    out = []
    for _ in range(n):
        _, sz, o, i, ten, p = _muc(b, p, e, f, False)
        out.append((ten, i, o, sz))
    return out


def doc_tpf(b):
    """[(tên, mã định dạng, dữ liệu DDS)] của một TPF bản PC."""
    if b[:4] != b"TPF\0":
        raise ValueError("không phải TPF")
    n, nen_tang, ma = U("<I", b, 8)[0], b[0xC], b[0xE]
    if nen_tang != 0:
        raise ValueError(f"TPF: nền tảng {nen_tang}, chỉ hiểu PC (0)")
    p, out = 0x10, []
    for _ in range(n):
        o, sz = U("<II", b, p)
        dd, loai, mip, co = b[p + 8:p + 12]
        t, co_float = U("<II", b, p + 12)
        p += 20
        if co_float == 1:  # có thêm dữ liệu kiểu số thực
            p += 8 + U("<I", b, p + 4)[0]
        if ma == 1:
            z = t
            while b[z:z + 2] != b"\0\0":
                z += 2
            ten = b[t:z].decode("utf-16-le")
        else:
            ten = b[t:b.index(b"\0", t)].decode("shift-jis")
        d = b[o:o + sz]
        if co in (2, 3):
            raise ValueError(f"TPF: {ten} nén kiểu DCP_EDGE, chưa hỗ trợ")
        out.append((ten, dd, d))
    return out


def duyet(b, ten="", sau=0):
    """Mở lồng nhau DCX/BND3, trả từng file lá: (đường dẫn trong gói, dữ liệu). TPF để nguyên."""
    m = bytes(b[:4])
    if m == b"DCX\0":
        yield from duyet(giai_dcx(b), ten, sau + 1)
    elif m == b"BND3":
        for t, _, d in doc_bnd3(b):
            yield from duyet(d, (ten + "|" if ten else "") + t, sau + 1)
    else:
        yield ten, b
