#!/bin/bash
# Dựng bản chạy thử trên PC (Linux x86-64 trong WSL). Chạy sau wsl_dung_cong_cu.sh và tools/lift/dich_ma.sh.
#   wsl_dung_game.sh runtime   chỉ dựng runtime (nhanh, không cần mã đã dịch)
#   wsl_dung_game.sh game      dựng trọn, gồm cả mã đã dịch (lâu)
# LUONG = số việc song song (mặc định 4).
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"; lam=/root/ds; ra="$lam/build/game"; dich="${1:-game}"
rsync -a --delete "$goc/repo/game/" "$lam/game/"
co=(); for d in softfloat zydis coremath; do t="$lam/build/recomp/_deps/$d-src"; [ -d "$t" ] && co+=("-DFETCHCONTENT_SOURCE_DIR_${d^^}=$t"); done
cmake -S "$lam/game" -B "$ra" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DX86RECOMP_DIR="$lam/x86recomp" -DMA_DA_DICH="$lam/lift/generated" -DRECOMP_LLVM_ROOT=/usr/lib/llvm-21 \
  -DBUILD_TESTING=OFF "${co[@]}" > "$ra.cmake.log" 2>&1 || { tail -30 "$ra.cmake.log"; exit 1; }
case "$dich" in
  runtime) dic=(recomp_runtime recomp_d3d9 recomp_dinput8 recomp_xinput recomp_online recomp_dsound recomp_quartz) ;;
  *) dic=(darksouls) ;;
esac
chay() { nice -n 5 ninja -C "$ra" "$@" >> "$ra.ninja.log" 2>&1 || { grep -E "error|FAILED|ninja:" "$ra.ninja.log" | head -40; exit 1; }; }
: > "$ra.ninja.log"
if [ "$dich" != runtime ]; then
  # Tệp mã trên 6 MB cần nhiều RAM để biên dịch: làm riêng sau các tệp khác, mỗi lần LUONG_TO tệp (mặc định 2).
  mapfile -t nho < <(find "$lam/lift/generated" -name '*.cpp' -size -5901k -printf 'CMakeFiles/ds_ma.dir%p.o\n')
  mapfile -t to < <(find "$lam/lift/generated" -name '*.cpp' -size +5900k -printf 'CMakeFiles/ds_ma.dir%p.o\n')
  [ "${#nho[@]}" -eq 0 ] || chay -j "${LUONG:-4}" "${nho[@]}"
  [ "${#to[@]}" -eq 0 ] || chay -j "${LUONG_TO:-2}" "${to[@]}"
fi
chay -j "${LUONG:-4}" "${dic[@]}"
tail -2 "$ra.ninja.log"
