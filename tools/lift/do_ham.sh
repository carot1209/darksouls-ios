#!/bin/bash
# Cho recomp_lift tự dò hàm trong exe + hai DLL FMOD, KHÔNG sinh mã. Ra danh sách điểm vào để đối chiếu.
#   wsl -d Ubuntu-26.04 -u root -- bash ".../repo/tools/lift/do_ham.sh" <bộ ký hiệu trong data/symbols> [thêm tham số cho recomp_lift]
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"
lam="${DS_WORK:-$HOME/ds}"
bo="${1:?tên bộ ký hiệu, ví dụ thu_rong}"; shift
ra="$lam/lift/$bo"; mkdir -p "$ra" "$lam/lift/pe"
cp -u "$goc/data/exe/DARKSOULS.exe" "$goc/data/exe/unpacked/fmodex.dll" "$goc/data/exe/fmod_event.dll" "$lam/lift/pe/"
sy="$goc/upstream/darksouls-mac"
cd "$lam/lift/pe"
/usr/bin/time -f "%es, RAM cao nhất %M KB" "$lam/bin/recomp_lift" \
  --exe DARKSOULS.exe --symbols "$goc/data/symbols/$bo" --manifest "$goc/repo/manifest/darksouls_steam.manifest" \
  --module fmodex.dll --symbols "$sy/symbols/fmodex" --manifest "$sy/manifest/fmodex.manifest" \
  --module fmod_event.dll --symbols "$sy/symbols/fmod_event" --manifest "$sy/manifest/fmod_event.manifest" --base 11000000 \
  --entries-out "$ra/diem_vao.tsv" --discover-only "$@" 2>&1 | tee "$ra/do_ham.log"
