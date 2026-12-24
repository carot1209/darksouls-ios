#!/bin/bash
# Dựng runtime x86recomp thành thư viện tĩnh cho iPhone, trên macOS có Xcode. Không cần gì của game.
#   dung.sh thu_vien   SDL3, FFmpeg, glslang, SPIRV-Cross (tĩnh) -> build/rt/prefix
#   dung.sh runtime    x86recomp + patches -> build/rt/ra/*.a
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

case "${1:-}" in thu_vien) thu_vien;; runtime) runtime;; *) echo "dung.sh thu_vien | runtime" >&2; exit 2;; esac
