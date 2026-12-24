#!/bin/bash
# Cài các gói Ubuntu mà dự án cần. Chạy bằng root trong WSL, chạy lại nhiều lần được.
#   wsl -d Ubuntu-26.04 -u root -- bash "/mnt/c/port/Dark Souls PTDE/repo/tools/setup/wsl_goi.sh"
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Tải song song cho nhanh.
echo 'Acquire::Queue-Mode "access"; Acquire::http::Pipeline-Depth "5"; Acquire::Languages "none";' \
  > /etc/apt/apt.conf.d/99ds-nhanh
apt-get update -qq

can=(
  # trình biên dịch và build
  build-essential clang lld llvm llvm-dev libc++-21-dev libc++abi-21-dev cmake ninja-build ccache git pkg-config
  python3-venv python3-dev unzip zip zstd xz-utils curl file jq
  # thư viện mà x86recomp link vào (bản chạy thử trên Linux)
  libsdl3-dev libavformat-dev libavcodec-dev libavutil-dev libswscale-dev
  glslang-dev glslang-tools spirv-cross libspirv-cross-c-shared-dev spirv-tools
  # Vulkan bằng CPU và màn hình ảo để chạy thử không cần cửa sổ
  libvulkan-dev mesa-vulkan-drivers vulkan-tools xvfb xauth imagemagick
  # gỡ nén fmodex.dll, chuyển video
  upx-ucl ffmpeg
)
co=(); thieu=()
for p in "${can[@]}"; do
  if [ -n "$(apt-cache madison "$p" 2>/dev/null | head -1)" ]; then co+=("$p"); else thieu+=("$p"); fi
done
echo "Không có trong kho: ${thieu[*]:-(không)}"
apt-get install -y -qq --no-install-recommends "${co[@]}" > /var/log/ds_apt.log 2>&1 || { tail -30 /var/log/ds_apt.log; exit 1; }
apt-get clean

echo "=== phiên bản"
for c in "clang --version" "cmake --version" "ninja --version" "glslangValidator --version" "spirv-cross --revision" "upx --version" "ffmpeg -version"; do
  printf '%-26s ' "$c"; $c 2>&1 | head -1 || true
done
pkg-config --modversion sdl3 libavcodec || true
ls /usr/lib/llvm-*/lib/libLLVMDemangle.a 2>/dev/null || echo "chưa có libLLVMDemangle.a"
df -h / | tail -1
