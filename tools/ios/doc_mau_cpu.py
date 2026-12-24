#!/usr/bin/env python3
"""Đọc file lấy mẫu CPU của app (Save/darksouls/profiles/profile-*.txt), gọi tên hàm bằng file chạy đúng bản đã cài.
   doc_mau_cpu.py <profile.txt> <file chạy DarkSouls> [từ giây] [tới giây]
In theo từng luồng: hàm đang chạy (mẫu trong cùng) và hàm có mặt trong ngăn xếp (tính cả phần nó gọi)."""
import bisect, collections, subprocess, sys

mau, chay = sys.argv[1:3]
tu, toi = float(sys.argv[3]) if len(sys.argv) > 3 else 0, float(sys.argv[4]) if len(sys.argv) > 4 else 1e9
ds = []
for l in subprocess.run(["llvm-nm-21", "-n", chay], capture_output=True, text=True, check=True).stdout.splitlines():
    p = l.split()
    if len(p) == 3 and p[1] in "tT":
        ds.append((int(p[0], 16) - 0x100000000, p[2]))
dc = [a for a, _ in ds]


def ten(s):
    if ":" in s:
        return s
    i = bisect.bisect_right(dc, int(s, 16)) - 1
    return ds[i][1] if i >= 0 else s


trong, co, tong, cho = collections.defaultdict(collections.Counter), collections.defaultdict(collections.Counter), collections.Counter(), []
# Dòng "# t=" đóng một chặng 10 giây: mẫu đứng trước nó thuộc chặng đó.
for l in open(mau, encoding="utf-8", errors="replace"):
    if l.startswith("# t="):
        if tu <= float(l[4:]) <= toi:
            for tid, *f in cho:
                tong[tid] += 1
                g = [ten(x) for x in f]
                trong[tid][g[0]] += 1
                for x in set(g):
                    co[tid][x] += 1
        cho = []
    elif len(p := l.split()) > 1:
        cho.append(p)
can = {n for d in (trong, co) for c in d.values() for n, _ in c.most_common(25)}
goi = dict(zip(can, subprocess.run(["llvm-cxxfilt-21", "-_", *can], capture_output=True, text=True).stdout.splitlines()))
for tid, n in tong.most_common():
    print(f"== luồng {tid}: {n} mẫu")
    for nhan, d in (("đang chạy", trong), ("có trong ngăn xếp", co)):
        print(f"  {nhan}:")
        for f, k in d[tid].most_common(25):
            print(f"    {100 * k / n:5.1f}%  {goi.get(f, f)[:110]}")
