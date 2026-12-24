#!/bin/bash
# Ghép mã game (.o biên dịch trên PC) với runtime và vỏ app (.a dựng trên máy Mac của GitHub) thành IPA chưa ký,
# ngay trên PC, trong WSL. Mã của game không rời khỏi máy này. IPA chứa mã game: không chia sẻ.
#   ghep_ipa.sh <số phiên bản>      ví dụ: ghep_ipa.sh 0.1
# Cần: tools/lift/bien_dich.sh đã chạy xong; data/ios_ra/ là artifact mới nhất của runtime-ios.yml.
# NGUON, RA, X86RECOMP: chỗ khác với mặc định, cùng nghĩa như trong tools/lift/bien_dich.sh.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"; lam="${DS_WORK:-/root/ds}"; ban="${1:?thiếu số phiên bản}"
nguon="${NGUON:-$lam/lift/generated}"; o="${RA:-$lam/build/ios_ma}"; x86="${X86RECOMP:-$lam/x86recomp}"; ra="$goc/data/ios_ra"; w="$lam/build/ghep"; mkdir -p "$w"; rm -rf "$w/tbd" "$w/Payload"
. "$goc/repo/tools/lift/bien_dich.env"
clang++ "${CO_IOS[@]}" -include bit -I "$x86/src" -c "$x86/src/runtime/lifted_table.cpp" -o "$w/lifted_table.o"
find "$o" -name '*.o' | sort > "$w/o.txt"; echo "$w/lifted_table.o" >> "$w/o.txt"
thieu=$(comm -3 <(find "$nguon" -name '*.cpp' -printf '%f\n' | sed 's/cpp$/o/' | sort) <(find "$o" -name '*.o' -printf '%f\n' | sort))
[ -z "$thieu" ] || { echo "LỖI: mã game biên dịch chưa đủ hoặc thừa: $(echo $thieu | head -c 300)"; exit 1; }
# Ký hiệu hệ thống mà mã game cần, thêm vào danh sách máy Mac đã xác nhận cho runtime.
xargs -a "$w/o.txt" llvm-nm-21 -u -j 2>/dev/null | grep '^_' | sort -u > "$w/can.txt"
{ xargs -a "$w/o.txt" llvm-nm-21 --defined-only -g -j; llvm-nm-21 --defined-only -g -j "$ra"/*.a; } 2>/dev/null | grep '^_' | sort -u > "$w/co.txt"
comm -23 "$w/can.txt" "$w/co.txt" > "$w/he.txt"
nen="$(python3 -I "$goc/repo/tools/ios/tao_tbd.py" "$ra/ky_hieu.txt" "$w/he.txt" "$w/tbd")"
# Thứ tự ghép là thứ tự chạy hàm khởi tạo toàn cục. Thư viện phải đứng sau mọi thư viện nó cần (như quan hệ NEEDED
# của các .so trên PC), mã game đứng cuối. Sai thứ tự thì app văng trước cả main (bản 0.1: quartz trước runtime).
thu_tu=(image x87 hlsl gfx runtime audio xinput dinput8 online dsound quartz d3d9)
nap=(); for t in "${thu_tu[@]}"; do nap+=(-force_load "$ra/librecomp_$t.a"); done; nap+=(-force_load "$ra/libvo.a")
[ "$(ls "$ra"/librecomp_*.a | wc -l)" = "${#thu_tu[@]}" ] || { echo "LỖI: số thư viện librecomp khác danh sách thu_tu"; exit 1; }
for f in "$ra"/*.a; do case "$f" in */librecomp_*|*/libvo.a|*/libSDL3_test.a) ;; *) nap+=("$f");; esac; done
app="$w/Payload/DarkSouls.app"; mkdir -p "$app"
# shellcheck disable=SC2086
ld64.lld-21 -arch arm64 -platform_version ios 15.0 18.0 -dead_strip -ObjC -o "$app/DarkSouls" \
  "${nap[@]}" -filelist "$w/o.txt" $nen > "$w/lk.log" 2>&1 || { grep -v warning "$w/lk.log" | head -40; exit 1; }
cp "$goc/repo/ios/vo/Info.plist" "$app/"; cp -r "$goc/repo/ios/vo/Settings.bundle" "$app/"
sed -i "s|<string>0.1</string>|<string>$ban</string>|" "$app/Info.plist"
cp "$goc"/data/bieu_tuong/AppIcon*.png "$app/"
cp "$goc/data/exe/unpacked/fmodex.dll" "$app/fmodex.dll"
python3 -I "$goc/repo/tools/ios/kiem_khoi_tao.py" "$app/DarkSouls" "$ra" "${thu_tu[@]}" || exit 1
# Chưa ký, chỉ thư viện hệ thống, không thư mục Frameworks (LiveContainer không nạp được).
llvm-objdump-21 --macho --dylibs-used "$app/DarkSouls" | sed 1d | grep -vE '/usr/lib/|/System/Library/' && { echo "LỖI: có thư viện ngoài hệ thống"; exit 1; }
d="$goc/builds"; mkdir -p "$d"; ipa="$d/DarkSouls_$ban.ipa"; rm -f "$w/x.zip"; (cd "$w" && zip -qr -6 x.zip Payload); mv "$w/x.zip" "$ipa"
ls -la "$app/DarkSouls" "$ipa" | awk '{printf "%.1f MB  %s\n",$5/1048576,$NF}'
llvm-size-21 -A "$app/DarkSouls" | grep -E "__text|__eh_frame|__unwind_info|__gcc_except_tab|__const " | awk '{printf "  %-20s %.1f MB\n",$1,$2/1048576}'
