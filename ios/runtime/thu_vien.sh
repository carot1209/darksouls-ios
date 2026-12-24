# Thư viện mã nguồn mở mà runtime cần, dựng tĩnh cho iPhone. dung.sh nạp file này.
SDL_URL=https://github.com/libsdl-org/SDL/releases/download/release-3.4.20/SDL3-3.4.20.tar.gz
SDL_SUM=f3bb06f55bed9557227a700af2ea62e49497ebdf58037732a731a5fb3ef8581f
FF_URL=https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz
FF_SUM=8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e
GLSLANG_URL=https://github.com/KhronosGroup/glslang/archive/refs/tags/16.6.0.tar.gz
GLSLANG_SUM=9c09b901149c729df745057dafa815278aaa101b84d2b6e14f16a42de52f97f2
SPVX_URL=https://github.com/KhronosGroup/SPIRV-Cross/archive/refs/tags/vulkan-sdk-1.4.363.0.tar.gz
SPVX_SUM=f708982e88b763ef5b0394ed468fc2c3628f68cdab89f2e7a946cd628c04e721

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
