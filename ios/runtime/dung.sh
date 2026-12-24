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

lay() {  # <url> <sha256> <tên>: tải, kiểm mã băm, giải nén vào $src/<tên>
  local f="$src/$3.tar"
  [ -d "$src/$3" ] && return
  curl -fsSL --retry 3 -o "$f" "$1"
  [ "$(shasum -a 256 "$f" | cut -d' ' -f1)" = "$2" ] || { echo "LỖI: sai mã băm $3" >&2; exit 1; }
  mkdir "$src/$3"; tar -xf "$f" -C "$src/$3" --strip-components 1
}
cm() {  # <tên> <tuỳ chọn cmake...>
  local s="$src/$1"; shift
  cmake -S "$s" -B "$s/b" "${ios[@]}" "$@" > "$s.cm.log" 2>&1 || { tail -40 "$s.cm.log"; exit 1; }
  cmake --build "$s/b" -j "$n" > "$s.b.log" 2>&1 || { grep -E "error|FAILED" "$s.b.log" | head -30; exit 1; }
  cmake --install "$s/b" > /dev/null
}

thu_vien() {
  [ -f "$p/xong" ] && return
  echo "== SDL3"; lay "$SDL_URL" "$SDL_SUM" sdl
  cm sdl -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF
  echo "== glslang"; lay "$GLSLANG_URL" "$GLSLANG_SUM" glslang
  cm glslang -DENABLE_OPT=OFF -DENABLE_GLSLANG_BINARIES=OFF -DGLSLANG_TESTS=OFF -DBUILD_SHARED_LIBS=OFF
  echo "== SPIRV-Cross"; lay "$SPVX_URL" "$SPVX_SUM" spvx
  # Nền iOS mặc định, giống công cụ dich_msl trên PC.
  cm spvx -DSPIRV_CROSS_CLI=OFF -DSPIRV_CROSS_ENABLE_TESTS=OFF -DSPIRV_CROSS_SHARED=OFF -DSPIRV_CROSS_STATIC=ON
  echo "== FFmpeg"; lay "$FF_URL" "$FF_SUM" ffmpeg
  (cd "$src/ffmpeg"; ./configure --prefix="$p" --enable-cross-compile --target-os=darwin --arch=arm64 \
     --cc="xcrun --sdk iphoneos clang" --sysroot="$sdk" \
     --extra-cflags="-target arm64-apple-ios$DICH $co" --extra-ldflags="-target arm64-apple-ios$DICH" \
     --enable-static --disable-shared --disable-autodetect --disable-programs --disable-doc \
     --disable-avdevice --disable-avfilter --disable-swresample --disable-everything \
     --enable-decoder=mp3,mp3float,wmv3,vc1,wmav2,wmapro --enable-demuxer=asf,mp3 \
     --enable-parser=mpegaudio,vc1 --enable-protocol=file --enable-swscale > ../ff.log 2>&1 || { tail -20 ../ff.log ffbuild/config.log; exit 1; }
   make -j "$n" >> ../ff.log 2>&1 || { grep -E "error" ../ff.log | head -20; exit 1; }; make install > /dev/null)
  touch "$p/xong"
}

runtime() {
  local x="$src/x86recomp"
  if [ ! -d "$x" ]; then
    git clone -q https://github.com/aplaino/x86recomp "$x"; git -C "$x" -c advice.detachedHead=false checkout -q "$X86"
    for v in "$goc"/patches/x86recomp/*.patch; do patch -s -p1 -d "$x" < "$v"; done
    # Mọi phần của runtime thành thư viện tĩnh: LiveContainer không chạy app có thư mục Frameworks.
    sed -i '' -E 's/^(add_library\(recomp_[a-z0-9]+) SHARED/\1 STATIC/' "$x/CMakeLists.txt"
  fi
  # recomp_dbghelp không dùng tới, nhưng CMake đòi một thư mục mã nguồn cho nó.
  PKG_CONFIG_LIBDIR="$p/lib/pkgconfig" cmake -S "$x" -B "$x/b" "${ios[@]}" -DCMAKE_IGNORE_PREFIX_PATH= \
    -DRECOMP_LLVM_DEMANGLE_SRC="$x/src/runtime" -DRECOMP_HOST_CPU="$CPU" > "$w/rt.cm.log" 2>&1 || { tail -40 "$w/rt.cm.log"; exit 1; }
  cmake --build "$x/b" -j "$n" -k 0 --target recomp_runtime recomp_d3d9 recomp_dinput8 recomp_xinput recomp_online \
    recomp_dsound recomp_quartz > "$w/rt.b.log" 2>&1 || { grep -E "error:|FAILED" "$w/rt.b.log" | sort | uniq -c | head -60; exit 1; }
  find "$x/b" -name '*.a' -exec cp {} "$ra/" \;; cp "$p"/lib/*.a "$ra/"
  ls -la "$ra" | awk '{print $5,$9}'
}

SDL_URL=https://github.com/libsdl-org/SDL/releases/download/release-3.4.20/SDL3-3.4.20.tar.gz
SDL_SUM=f3bb06f55bed9557227a700af2ea62e49497ebdf58037732a731a5fb3ef8581f
FF_URL=https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz
FF_SUM=8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e
GLSLANG_URL=https://github.com/KhronosGroup/glslang/archive/refs/tags/16.6.0.tar.gz
GLSLANG_SUM=9c09b901149c729df745057dafa815278aaa101b84d2b6e14f16a42de52f97f2
SPVX_URL=https://github.com/KhronosGroup/SPIRV-Cross/archive/refs/tags/vulkan-sdk-1.4.363.0.tar.gz
SPVX_SUM=f708982e88b763ef5b0394ed468fc2c3628f68cdab89f2e7a946cd628c04e721
case "${1:-}" in thu_vien) thu_vien;; runtime) runtime;; *) echo "dung.sh thu_vien | runtime" >&2; exit 2;; esac
