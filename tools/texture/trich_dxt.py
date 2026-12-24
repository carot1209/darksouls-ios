"""Gom mọi texture DXT của game (lớp to nhất, bỏ bản trùng) vào một file để thử bộ chuyển ASTC: trich_dxt.py <thư mục ra>
dxt.bin: từng mục = kiểu DXT (1/3/5), rộng, cao, số mip, cỡ dữ liệu, cỡ tên (6 số 32-bit), tên, dữ liệu."""
import collections, hashlib, mmap, multiprocessing, os, struct, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import dsgoi

KIEU = {b"DXT1": 1, b"DXT2": 3, b"DXT3": 3, b"DXT4": 5, b"DXT5": 5}


def tpf_trong(b):
    """Mọi TPF trong một file của gói, kể cả trong BND3 và BDF3 lồng nhau."""
    for ten, d in dsgoi.duyet(b):
        m = bytes(d[:4])
        if m == b"TPF\0":
            yield d
        elif m == b"BDF3":  # dữ liệu không kèm mục lục: tìm từng file DCX/TPF
            i = 0
            while (i := d.find(b"DCX\0", i)) >= 0:
                yield from tpf_trong(d[i:i + dsgoi.dai_dcx(d, i)])
                i += 4
            i = 0
            while (i := d.find(b"TPF\0", i)) >= 0:
                yield d[i:]
                i += 4


def lam(viec):
    n, o, sz = viec
    out, loi = [], 0
    with open(os.path.join(GAME, f"dvdbnd{n}.bdt"), "rb") as f:
        f.seek(o)
        b = f.read(sz)
    try:
        for t in tpf_trong(b):
            for ten, _, d in dsgoi.doc_tpf(t):
                k = KIEU.get(bytes(d[84:88]))
                if bytes(d[:4]) != b"DDS " or not k:
                    out.append((None, bytes(d[84:88]), 0, 0, 0, ten, b"")); continue
                h, w = struct.unpack_from("<II", d, 12)
                mip = max(1, struct.unpack_from("<I", d, 28)[0])
                co = max(1, (w + 3) // 4) * max(1, (h + 3) // 4) * (8 if k == 1 else 16)
                out.append((hashlib.md5(d).digest(), k, w, h, mip, ten, bytes(d[128:128 + co])))
    except ValueError as e:
        loi = str(e)
    return out, loi


GAME = dsgoi.thu_muc_game()
if __name__ == "__main__":
    viec = [(n, o, sz) for n in range(4) for _, sz, o in dsgoi.muc_luc(GAME, n)]
    co, dem, khac, loi = set(), collections.Counter(), collections.Counter(), collections.Counter()
    with open(os.path.join(sys.argv[1], "dxt.bin"), "wb") as ra, multiprocessing.Pool(6) as p:
        for ds, l in p.imap_unordered(lam, viec, chunksize=8):
            if l:
                loi[l[:60]] += 1
            for md, k, w, h, mip, ten, d in ds:
                if md is None:
                    khac[k] += 1
                elif md not in co:
                    co.add(md)
                    dem[k] += 1
                    t = ten.encode()
                    ra.write(struct.pack("<6I", k, w, h, mip, len(d), len(t)) + t + d)
    print("texture khác nhau:", dict(dem), "không phải DXT:", dict(khac), "lỗi:", dict(loi))
