#!/bin/bash
# Làm lại toàn bộ khâu dịch theo đúng thứ tự: dò hàm -> lọc điểm vào giả -> dịch sang C++.
#   wsl -d Ubuntu-26.04 -u root -- bash ".../repo/tools/lift/chay_het.sh"
# (Bảng nhảy data/symbols/darksouls/jumptables.tsv do bang_nhay.py đọc từ exe, chỉ cần làm một lần.)
set -euo pipefail
day="$(cd "$(dirname "$0")" && pwd)"; goc="$(cd "$day/../../.." && pwd)"; lam="${DS_WORK:-$HOME/ds}"
bash "$day/do_ham.sh" darksouls | tail -3
cp "$lam/lift/darksouls/diem_vao.tsv" "$goc/data/lift/diem_vao_day_du.tsv"
python3 "$day/loc_diem_vao.py" "$goc/data/exe/DARKSOULS.exe" "$goc/data/lift/diem_vao_day_du.tsv" \
  "$goc/data/symbols/darksouls/khong_phai_ma.txt"
bash "$day/dich_ma.sh" "$@" | tail -12
cp "$lam/lift/diem_vao.tsv" "$goc/data/lift/diem_vao_loc.tsv"
for v in $(sed -n 's/^entry \([0-9A-F]*\).*/\1/p' "$goc/repo/manifest/darksouls_steam.manifest") 00ACF9BF; do
  grep -q "^$v" "$goc/data/lift/diem_vao_loc.tsv" || { echo "LỖI: $v không có trong bản dịch"; exit 1; }
done
echo "Đủ mọi điểm vào khai trong manifest."
