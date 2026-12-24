#!/usr/bin/env python3
"""Kiểm thứ tự chạy các hàm khởi tạo toàn cục (__init_offsets) trong file chạy đã ghép.
   kiem_khoi_tao.py <file chạy> <thư mục .a> <tên librecomp theo thứ tự...>
Mỗi hàm của librecomp_X phải chạy trước mọi hàm của thư viện đứng sau X, và bảng hàm của game chạy sau tất cả."""
import pathlib, struct, subprocess, sys

d = pathlib.Path(sys.argv[1]).read_bytes()
ra, thu_tu = pathlib.Path(sys.argv[2]), sys.argv[3:]
ncmds = struct.unpack_from("<I", d, 16)[0]
p, goc, init = 32, None, None
for _ in range(ncmds):
    cmd, cs = struct.unpack_from("<II", d, p)
    if cmd == 0x19:
        ten = d[p + 8:p + 24].rstrip(b"\0")
        if ten == b"__TEXT":
            goc = struct.unpack_from("<Q", d, p + 24)[0]
        for i in range(struct.unpack_from("<I", d, p + 64)[0]):
            q = p + 72 + 80 * i
            if d[q:q + 16].rstrip(b"\0") == b"__init_offsets":
                n, off = struct.unpack_from("<QI", d, q + 40)
                init = struct.unpack_from(f"<{n // 4}I", d, off)
    p += cs
if goc is None or not init:
    sys.exit("LỖI: không đọc được __init_offsets")


def nm(f):
    return subprocess.run(["llvm-nm-21", str(f)], capture_output=True, text=True, check=True).stdout.splitlines()


ten = {}
for l in nm(sys.argv[1]):
    t = l.split()
    if len(t) == 3 and t[1] in "tT":
        ten.setdefault(int(t[0], 16) - goc, t[2])
hang = {}
for i, t in enumerate(thu_tu):
    for l in nm(ra / f"librecomp_{t}.a"):
        s = l.split()
        if len(s) == 3 and s[2].startswith("__GLOBAL__sub_I_"):
            hang[s[2]] = i
hang["__GLOBAL__sub_I_lifted_table.cpp"] = len(thu_tu)
day = [ten.get(o, hex(o)) for o in init]
co = [(s, hang[s]) for s in day if s in hang]
sai = [(a[0], b[0]) for a, b in zip(co, co[1:]) if a[1] > b[1]]
if sai or len(co) != len(hang) or co[-1][0] != "__GLOBAL__sub_I_lifted_table.cpp":
    sys.exit(f"LỖI: thứ tự khởi tạo sai: {sai or sorted(set(hang) - {s for s, _ in co}) or co[-1]}")
print(f"thứ tự khởi tạo đúng: {len(day)} hàm, {len(co)} của librecomp và mã game")
