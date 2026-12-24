#!/bin/bash
# Dịch mã máy x86 của exe và hai DLL FMOD thành C++ (~/ds/lift/generated trong WSL).
#   wsl -d Ubuntu-26.04 -u root -- bash ".../repo/tools/lift/dich_ma.sh" [thêm tham số cho recomp_lift]
# Kết quả là mã dẫn xuất từ game: chỉ để trên máy bạn, không đưa lên git.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"
lam="${DS_WORK:-$HOME/ds}"
ra="${RA:-$lam/lift/generated}"; mkdir -p "$ra" "$lam/lift/pe"
cp -u "$goc/data/exe/DARKSOULS.exe" "$goc/data/exe/unpacked/fmodex.dll" "$goc/data/exe/fmod_event.dll" "$lam/lift/pe/"
(cd "$lam/lift/pe" && sha256sum -c --quiet <<'BAM'
67bcab513c8f0ed6164279d85f302e06b1d8a53abff5df7f3d10e1d4dfd81459  DARKSOULS.exe
9f89fcbb6264d84ae8af4efc629a2d11a9d88000138f4319218e965ddf0d7751  fmodex.dll
3e76fc8f41b296d13db2fdff7d8c4abf65163309e50f9d9cba9a9913c73d63e2  fmod_event.dll
BAM
)
sy="$goc/upstream/darksouls-mac"
cd "$lam/lift/pe"
/usr/bin/time -f "%es, RAM cao nhất %M KB" "$lam/bin/recomp_lift" \
  --exe DARKSOULS.exe --symbols "$goc/data/symbols/darksouls" --manifest "$goc/repo/manifest/darksouls_steam.manifest" \
  --module fmodex.dll --symbols "$sy/symbols/fmodex" --manifest "$sy/manifest/fmodex.manifest" \
  --module fmod_event.dll --symbols "$sy/symbols/fmod_event" --manifest "$sy/manifest/fmod_event.manifest" --base 11000000 \
  --not-code "$goc/data/symbols/darksouls/khong_phai_ma.txt" --x87-fast --wide-addr --inline-small 20 --inline-header noi_tuyen.h \
  --entries-out "$lam/lift/diem_vao.tsv" --out "$ra" "$@" 2>&1 | tee "$lam/lift/dich_ma.log"
du -sh "$ra"; ls "$ra" | wc -l
