#!/bin/bash
# Biên dịch toàn bộ mã đã dịch (~/ds/lift/generated) thành .o cho iPhone, ngay trên PC trong WSL.
#   wsl -d Ubuntu-26.04 -u root -- bash ".../repo/tools/lift/bien_dich.sh" [số việc song song=4]
# Biến NGUON (mã đã dịch), RA (nơi để .o), X86RECOMP (mã x86recomp đã vá) để dựng một bản khác cạnh bản đang dùng.
# Chỉ biên dịch lại tệp nào đổi (ninja). Kết quả ở ~/ds/build/ios_ma, chứa mã của game: không đưa lên git.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"; lam="${DS_WORK:-$HOME/ds}"; viec="${1:-4}"
. "$goc/repo/tools/lift/bien_dich.env"
nguon="${NGUON:-$lam/lift/generated}"; ra="${RA:-$lam/build/ios_ma}"; mkdir -p "$ra"
{
  # Đường dẫn dự án có dấu cách: ninja cần "$ " và lệnh cần dấu nháy.
  printf 'co ='; printf " '%s'" "${CO_IOS[@]}" -I "${X86RECOMP:-$lam/x86recomp}/src" -I "$goc/repo/game"; echo
  printf 'rule cc\n  command = clang++ $co -MMD -MF $out.d -c $in -o $out\n  depfile = $out.d\n  deps = gcc\n  description = $in\n'
  for f in "$nguon"/*.cpp; do echo "build $(basename "$f" .cpp).o: cc $f"; done
} > "$ra/build.ninja"
bd=$(date +%s)
# Tệp mã trên 6 MB cần nhiều RAM: làm riêng, mỗi lần 2 tệp.
mapfile -t nho < <(find "$nguon" -name '*.cpp' -size -5901k -printf '%f\n' | sed 's/\.cpp$/.o/')
mapfile -t to < <(find "$nguon" -name '*.cpp' -size +5900k -printf '%f\n' | sed 's/\.cpp$/.o/')
kq=ổn; : > "$ra/log.txt"
[ "${#nho[@]}" -eq 0 ] || nice -n 5 ninja -C "$ra" -j "$viec" -k 0 "${nho[@]}" >> "$ra/log.txt" 2>&1 || kq=HỎNG
[ "${#to[@]}" -eq 0 ] || nice -n 5 ninja -C "$ra" -j 2 -k 0 "${to[@]}" >> "$ra/log.txt" 2>&1 || kq=HỎNG
echo "biên dịch: $kq, $(($(date +%s)-bd)) giây với $viec việc song song"
[ "$kq" = ổn ] || grep -E "error|FAILED" "$ra/log.txt" | head -20
llvm-size-21 -A "$ra"/*.o | awk '/^__/{a[$1]+=$2} END{for(k in a) printf "  %-20s %8.1f MB\n",k,a[k]/1048576}' | sort -k2 -rn | head -8
echo "  $(ls "$ra"/*.o | wc -l) tệp .o, $(du -sh "$ra" | cut -f1)"
