#!/bin/bash
# Dựng runtime x86recomp thành thư viện tĩnh cho iPhone, trên macOS có Xcode. Không cần gì của game.
#   dung.sh thu_vien   SDL3, FFmpeg, glslang, SPIRV-Cross (tĩnh) -> build/rt/prefix
#   dung.sh runtime    x86recomp + patches -> build/rt/ra/*.a
#   dung.sh vo         vỏ app (ios/vo) -> build/rt/ra/libvo.a, và ky_hieu.txt: ký hiệu hệ thống nào ở thư viện nào.
#                      PC dùng danh sách đó để ghép phần game vào mà không cần SDK của Apple.
# Phiên bản và mã băm thư viện lấy theo darksouls-mac tools/deps.sh.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../.." && pwd)"; w="$goc/build/rt"; p="$w/prefix"; src="$w/src"; ra="$w/ra"
mkdir -p "$p" "$src" "$ra"
X86=33581ac; DICH=15.0; CPU=apple-a13; n="$(sysctl -n hw.ncpu)"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
co="-mcpu=$CPU -ffile-prefix-map=$w=rt"
ios=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$DICH" -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_INSTALL_PREFIX="$p"
  -DCMAKE_PREFIX_PATH="$p" -DCMAKE_FIND_ROOT_PATH="$p" "-DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew;/usr/local"
  "-DCMAKE_C_FLAGS=$co" "-DCMAKE_CXX_FLAGS=$co" "-DCMAKE_OBJCXX_FLAGS=$co" "-DCMAKE_OBJC_FLAGS=$co")

. "$goc/ios/runtime/thu_vien.sh"

runtime() {
  local x="$src/x86recomp"
  if [ ! -d "$x" ]; then
    git clone -q https://github.com/aplaino/x86recomp "$x"; git -C "$x" -c advice.detachedHead=false checkout -q "$X86"
    for v in "$goc"/patches/x86recomp/*.patch; do patch -s -p1 -d "$x" < "$v"; done
    # Mọi phần của runtime thành thư viện tĩnh: LiveContainer không chạy app có thư mục Frameworks.
    sed -i '' -E 's/^( *add_library\(recomp_[a-z0-9]+) SHARED/\1 STATIC/' "$x/CMakeLists.txt"
  fi
  # recomp_dbghelp không dùng tới, nhưng CMake đòi một thư mục mã nguồn cho nó.
  PKG_CONFIG_LIBDIR="$p/lib/pkgconfig" cmake -S "$x" -B "$x/b" "${ios[@]}" -DCMAKE_IGNORE_PREFIX_PATH= \
    -DRECOMP_LLVM_DEMANGLE_SRC="$x/src/runtime" -DRECOMP_HOST_CPU="$CPU" > "$w/rt.cm.log" 2>&1 || { tail -40 "$w/rt.cm.log"; exit 1; }
  cmake --build "$x/b" -j "$n" --target recomp_runtime recomp_d3d9 recomp_dinput8 recomp_xinput recomp_online \
    recomp_dsound recomp_quartz -- -k 0 > "$w/rt.b.log" 2>&1 || { grep -E "error:|FAILED" "$w/rt.b.log" | sort | uniq -c | head -60 || true; tail -15 "$w/rt.b.log"; exit 1; }
  find "$x/b" -name '*.a' -exec cp {} "$ra/" \;; cp "$p"/lib/*.a "$ra/"
  # Thiếu phần nào thì báo ngay ở đây, đừng để tới lúc liên kết.
  local thieu=""; for l in runtime d3d9 gfx hlsl image x87 audio dsound dinput8 xinput online quartz; do
    [ -f "$ra/librecomp_$l.a" ] || thieu="$thieu $l"; done
  [ -z "$thieu" ] || { echo "LỖI: thiếu thư viện:$thieu"; exit 1; }
  ls -la "$ra" | awk '{print $5,$9}'
}

vo() {
  local v="$w/vo" x="$src/x86recomp" f d nen=(); rm -rf "$v"; mkdir -p "$v"
  local c=(-isysroot "$sdk" -arch arm64 -miphoneos-version-min="$DICH" -O2 -Wall -I"$p/include" -I"$x/src")
  # shellcheck disable=SC2206
  c+=($co)
  xcrun clang "${c[@]}" -c "$goc/ios/vo/ho_tro.c" -o "$v/ho_tro.o"
  xcrun clang++ "${c[@]}" -std=c++20 -c "$goc/ios/vo/cai_dat.cpp" -o "$v/cai_dat.o"
  for f in chay_game nhip_khung cham; do xcrun clang++ "${c[@]}" -std=c++20 -c "$goc/game/$f.cpp" -o "$v/$f.o"; done
  xcrun clang++ "${c[@]}" -std=c++20 -fobjc-arc -c "$goc/ios/vo/main.mm" -o "$v/main.o"
  xcrun clang++ "${c[@]}" -std=c++20 -fobjc-arc -c "$goc/ios/vo/tay_cam_ao.mm" -o "$v/tay_cam_ao.o"
  xcrun clang++ "${c[@]}" -std=c++20 -fobjc-arc -c "$goc/ios/vo/du_lieu.mm" -o "$v/du_lieu.o"
  # Phần tìm và xoá dữ liệu trùng thử ngay trên macOS, bằng file giả.
  xcrun --sdk macosx clang++ -std=c++20 -fobjc-arc -framework Foundation "$goc/ios/thu_du_lieu/main.mm" "$goc/ios/vo/du_lieu.mm" -o "$v/thu_du_lieu"
  "$v/thu_du_lieu"; rm "$v/thu_du_lieu"
  rm -f "$ra/libvo.a"; xcrun ar rcs "$ra/libvo.a" "$v"/*.o
  # Liên kết thử với SDK thật. Phần của game còn thiếu nên cho phép tìm lúc chạy; file này chỉ để đọc danh sách.
  for f in "$ra"/librecomp_*.a "$ra/libvo.a"; do nen+=(-force_load "$f"); done
  for f in "$ra"/*.a; do case "$f" in */librecomp_*|*/libvo.a|*/libSDL3_test.a) ;; *) nen+=("$f");; esac; done
  for f in Foundation UIKit Metal QuartzCore MetalFX GameController CoreMotion CoreHaptics AVFoundation AudioToolbox \
           CoreAudio CoreBluetooth CoreGraphics CoreVideo CoreMedia OpenGLES UniformTypeIdentifiers VideoToolbox \
           CoreText ImageIO Security; do
    d="$sdk/System/Library/Frameworks/$f.framework"; [ -d "$d" ] && nen+=(-framework "$f"); done
  xcrun clang++ -isysroot "$sdk" -arch arm64 -miphoneos-version-min="$DICH" "${nen[@]}" -lobjc -lz -lbz2 -liconv \
    -ObjC -Wl,-dead_strip_dylibs -Wl,-undefined,dynamic_lookup -o "$v/thu" > "$w/vo.lk.log" 2>&1 \
    || { grep -vE "^ld: warning" "$w/vo.lk.log" | head -40; exit 1; }
  { echo "# thu vien"; xcrun otool -L "$v/thu" | sed 1d | awk '{print $1}'; echo "# ky hieu"; xcrun nm -m -u "$v/thu"; } > "$ra/ky_hieu.txt"
  echo "ký hiệu: $(grep -c 'external' "$ra/ky_hieu.txt"), chưa có nguồn (phần của game):"
  [ -s "$ra/libvo.a" ] && echo "libvo.a: $(stat -f %z "$ra/libvo.a") byte"
  grep "dynamically looked up" "$ra/ky_hieu.txt" | awk '{for(i=1;i<=NF;i++) if($i ~ /^_/){print $i; break}}' | xcrun c++filt | head -40 || true
}

case "${1:-}" in thu_vien) thu_vien;; runtime) runtime;; vo) vo;; *) echo "dung.sh thu_vien | runtime | vo" >&2; exit 2;; esac
