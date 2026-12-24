"""Chép một IPA và thêm file vào trong gói .app. Dùng để chèn dữ liệu lấy từ game trên máy bạn, sau khi
bản dựng công khai (không có gì của game) đã xong. App ký lại khi cài nên chèn thêm file là được.

  python -I chen_file.py <vào.ipa> <ra.ipa> <file> [<file> ...]
"""
import os
import sys
import zipfile

sys.stdout.reconfigure(encoding="utf-8")


def main():
    vao, ra, them = sys.argv[1], sys.argv[2], sys.argv[3:]
    if os.path.abspath(vao) == os.path.abspath(ra):
        sys.exit("file ra phải khác file vào")
    ten = {os.path.basename(f) for f in them}
    with zipfile.ZipFile(vao) as a, zipfile.ZipFile(ra, "w", zipfile.ZIP_DEFLATED) as b:
        goi = {n.split("/")[1] for n in a.namelist() if n.startswith("Payload/") and n.count("/") >= 2}
        if len(goi) != 1 or not next(iter(goi)).endswith(".app"):
            sys.exit(f"IPA phải có đúng một gói .app, thấy: {goi}")
        goc = f"Payload/{next(iter(goi))}/"
        for i in a.infolist():
            if i.filename in {goc + t for t in ten}:
                continue  # thay file cũ cùng tên
            b.writestr(i, a.read(i.filename))  # ZipInfo giữ nguyên quyền chạy của file thực thi
        for f in them:
            b.write(f, goc + os.path.basename(f))
    with zipfile.ZipFile(ra) as b:
        assert b.testzip() is None
    print(f"{ra}: {os.path.getsize(ra) / 1e6:.1f} MB, thêm {sorted(ten)} vào {goc}")


if __name__ == "__main__":
    main()
