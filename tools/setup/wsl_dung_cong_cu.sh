#!/bin/bash
# Dựng công cụ của dự án trong WSL: dich_msl (shader) và recomp_lift (mã máy x86 -> C++).
# Làm việc trên ổ ext4 của Ubuntu (~/ds) vì ổ C: qua /mnt/c rất chậm. Chạy lại được.
#   wsl -d Ubuntu-26.04 -u root -- bash "/mnt/c/port/Dark Souls PTDE/repo/tools/setup/wsl_dung_cong_cu.sh"
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"   # .../Dark Souls PTDE
lam="${DS_WORK:-$HOME/ds}"
viec="${JOBS:-3}"                               # máy ít RAM: đừng tăng quá
mkdir -p "$lam/bin" "$lam/build"

# Mã nền. x86recomp lấy từ nhánh darksouls (33581ac), KHÔNG phải bản mà darksouls-mac ghim (6eab116):
# exe Steam cần steam_api.cpp, phim cần quartz.cpp, hai file đó chỉ có ở bản mới.
# Chép kiểu "chỉ ghi đè file khác" để lần dựng sau không phải biên dịch lại từ đầu.
apt-get install -y -qq rsync > /dev/null 2>&1 || true
for d in x86recomp darksouls-mac; do
  mkdir -p "$lam/$d"
  rsync -a --checksum --delete --exclude=.git --exclude=vendor --no-owner --no-group "$goc/upstream/$d/" "$lam/goc_$d/"
done
rsync -a --checksum --delete "$lam/goc_darksouls-mac/" "$lam/darksouls-mac/"
# Bản vá của dự án: áp lên bản chép tạm rồi mới đồng bộ sang cây dựng.
rm -rf "$lam/va_x86recomp"; cp -a "$lam/goc_x86recomp" "$lam/va_x86recomp"
for p in "$goc"/repo/patches/x86recomp/*.patch; do
  [ -e "$p" ] || continue
  patch -s -p1 -d "$lam/va_x86recomp" < "$p" || { echo "Bản vá không khớp: $p"; exit 1; }
done
rsync -a --checksum --delete "$lam/va_x86recomp/" "$lam/x86recomp/"
X="$lam/x86recomp"

# 1. Bộ dịch shader: chỉ cần phần hlsl và shader_compile, không cần cả runtime.
bd="$lam/build/dich_msl"; mkdir -p "$bd"
cat > "$bd/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION 3.25)
project(dich_msl CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(Threads REQUIRED)
find_package(SPIRV-Tools-opt CONFIG)
find_package(glslang CONFIG REQUIRED)
add_executable(dich_msl "$goc/repo/tools/shader/dich_msl.cpp"
  $X/src/runtime/hlsl/preprocess.cpp $X/src/runtime/hlsl/parse.cpp $X/src/runtime/hlsl/check.cpp
  $X/src/runtime/hlsl/glsl.cpp $X/src/runtime/hlsl/hlsl.cpp $X/src/runtime/hlsl/bytecode.cpp
  $X/src/runtime/gfx/shader_compile.cpp)
target_include_directories(dich_msl PRIVATE $X/src)
target_link_libraries(dich_msl PRIVATE glslang::glslang glslang::SPIRV
  glslang::glslang-default-resource-limits spirv-cross-c-shared Threads::Threads)
EOF
cmake -S "$bd" -B "$bd/out" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=clang++ > "$bd/cmake.log" 2>&1 || { tail -30 "$bd/cmake.log"; exit 1; }
cmake --build "$bd/out" -j "$viec" 2>&1 | grep -E "error|warning: unused|FAILED|Linking" || true
cp "$bd/out/dich_msl" "$lam/bin/"

# 2. Bộ dịch mã: cùng CMake của x86recomp, chỉ dựng đích recomp_lift.
llvm="$(ls -d /usr/lib/llvm-* | sort -V | tail -1)"
cmake -S "$X" -B "$lam/build/recomp" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ -DRECOMP_LLVM_ROOT="$llvm" \
  > "$lam/build/recomp.log" 2>&1 || { tail -40 "$lam/build/recomp.log"; exit 1; }
cmake --build "$lam/build/recomp" -j "$viec" --target recomp_lift 2>&1 | grep -E "error|FAILED|Linking CXX exec" || true
cp "$(find "$lam/build/recomp" -name recomp_lift -type f | head -1)" "$lam/bin/"
ls -la "$lam/bin"
