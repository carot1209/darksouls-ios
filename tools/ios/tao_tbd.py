"""Từ danh sách ký hiệu máy Mac xuất ra (dung.sh vo), viết các file .tbd tối thiểu để ghép trên PC.

  tao_tbd.py <ky_hieu.txt> <ký hiệu mã game còn cần> <thư mục ra>
In ra tham số cho trình ghép. Ký hiệu chỉ mã game cần được xếp vào libc++ (tên C++) hoặc libSystem.
"""
import pathlib
import re
import sys

NGOAI = re.compile(r"\(undefined\) (?:weak )?(?:private )?external (?:\[[^]]*\] )?(\S+) \(from ([^)]+)\)")


def ten(duong_dan):
    t = duong_dan.rsplit("/", 1)[1]
    return t.split(".")[0] if t.endswith(".dylib") else t


def main():
    vao, them, ra = sys.argv[1:]
    thu_vien, co = {}, {}
    phan = ""
    for d in open(vao, encoding="utf-8"):
        d = d.strip()
        if d.startswith("#"):
            phan = d
        elif phan == "# thu vien" and d:
            thu_vien[ten(d)] = d
        elif m := NGOAI.search(d):
            co.setdefault(m[2], set()).add(m[1])
    da_co = set().union(*co.values())
    for s in open(them, encoding="utf-8").read().split():
        if s not in da_co:
            co["libc++" if s.startswith("__Z") else "libobjc" if s.startswith("_OBJC_") else "libSystem"].add(s)
    goc = pathlib.Path(ra)
    goc.mkdir(parents=True)
    for t, ds in sorted(co.items()):
        if t not in thu_vien:
            sys.exit(f"không biết đường dẫn của thư viện {t}")
        lop = sorted(s[len("_OBJC_CLASS_$_"):] for s in ds if s.startswith("_OBJC_CLASS_$_"))
        kh = sorted(s for s in ds if not s.startswith("_OBJC_") or s.startswith("_OBJC_EHTYPE_"))
        v = ["--- !tapi-tbd", "tbd-version: 4", "targets: [ arm64-ios ]", f"install-name: '{thu_vien[t]}'",
             "exports:", "  - targets: [ arm64-ios ]"]
        if kh:
            v.append("    symbols: [ " + ", ".join(f"'{s}'" for s in kh) + " ]")
        if lop:
            v.append("    objc-classes: [ " + ", ".join(lop) + " ]")
        f = goc / (t.replace("+", "x") + ".tbd")
        f.write_text("\n".join(v) + "\n...\n", encoding="utf-8", newline="\n")
        print(f)


main()
