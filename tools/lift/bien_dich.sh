#!/bin/bash
# Biên dịch toàn bộ mã đã dịch (~/ds/lift/generated) thành .o cho iPhone, ngay trên PC trong WSL.
#   wsl -d Ubuntu-26.04 -u root -- bash ".../repo/tools/lift/bien_dich.sh" [số việc song song=4]
# Chỉ biên dịch lại tệp nào đổi (ninja). Kết quả ở ~/ds/build/ios_ma, chứa mã của game: không đưa lên git.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"; lam="${DS_WORK:-$HOME/ds}"; viec="${1:-4}"
. "$goc/repo/tools/lift/bien_dich.env"
nguon="$lam/lift/generated"; ra="$lam/build/ios_ma"; mkdir -p "$ra"
{
  # Đường dẫn dự án có dấu cách: ninja cần "$ " và lệnh cần dấu nháy.
  printf 'co ='; printf " '%s'" "${CO_IOS[@]}" -I "$lam/x86recomp/src"; echo
  printf 'rule cc\n  command = clang++ $co -MMD -MF $out.d -c $in -o $out\n  depfile = $out.d\n  deps = gcc\n  description = $in\n'
  for f in "$nguon"/*.cpp; do echo "build $(basename "$f" .cpp).o: cc $f"; done
} > "$ra/build.ninja"
bd=$(date +%s)
ninja -C "$ra" -j "$viec" -k 0 > "$ra/log.txt" 2>&1 && kq=ổn || kq=HỎNG
echo "biên dịch: $kq, $(($(date +%s)-bd)) giây với $viec việc song song"
[ "$kq" = ổn ] || grep -E "error|FAILED" "$ra/log.txt" | head -20
llvm-size-21 -A "$ra"/*.o | awk '/^__/{a[$1]+=$2} END{for(k in a) printf "  %-20s %8.1f MB\n",k,a[k]/1048576}' | sort -k2 -rn | head -8
echo "  $(ls "$ra"/*.o | wc -l) tệp .o, $(du -sh "$ra" | cut -f1)"
