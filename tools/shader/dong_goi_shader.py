"""Gói các shader Metal đã dịch thành một file shaders.bin cho app dò máy (ios/do_may).

  python -I dong_goi_shader.py <thư mục .metal có bao_cao.tsv> <shaders.bin>

File ra chứa shader dịch từ game của bạn: chỉ để trên máy bạn, không đưa lên git.
Cấu trúc: "DSSH", phiên bản, số mục, cỡ gốc, cỡ nén (uint32); rồi mỗi mục 32 byte (MucShader trong
main.mm); rồi toàn bộ mã MSL nối liền, nén DEFLATE không có đầu zlib (COMPRESSION_ZLIB của Apple).
"""
import os
import struct
import sys
import zlib

sys.stdout.reconfigure(encoding="utf-8")


def main():
    vao, ra = sys.argv[1:3]
    dong = open(os.path.join(vao, "bao_cao.tsv"), encoding="utf-8").read().splitlines()
    cot = dong[0].split("\t")
    muc, ma, vi_tri = [], [], 0
    for l in dong[1:]:
        m = dict(zip(cot, l.split("\t")))
        if m["ket_qua"] != "ok":
            continue
        b = open(os.path.join(vao, m["hash"] + ".metal"), "rb").read()
        muc.append(struct.pack("<QBBBBIIIII", int(m["hash"], 16), m["loai"] == "ps", int(m["mau_ra"]),
                               int(m["ghi_do_sau"]), 0, int(m["varyings"], 16), int(m["sampler"], 16),
                               vi_tri, len(b), int(m["thanh_ghi_c"])))
        ma.append(b)
        vi_tri += len(b)
    goc = b"".join(ma)
    z = zlib.compressobj(9, zlib.DEFLATED, -15)
    nen = z.compress(goc) + z.flush()
    assert zlib.decompress(nen, -15) == goc and all(len(m) == 32 for m in muc)
    with open(ra, "wb") as f:
        f.write(b"DSSH" + struct.pack("<IIII", 1, len(muc), len(goc), len(nen)) + b"".join(muc) + nen)
    print(f"{len(muc)} shader, {len(goc) / 1e6:.1f} MB -> {os.path.getsize(ra) / 1e6:.2f} MB: {ra}")


if __name__ == "__main__":
    main()
