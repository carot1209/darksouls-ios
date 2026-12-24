#!/bin/bash
# Chạy thử game trên PC trong WSL, màn hình ảo, có giới hạn thời gian.
#   wsl_chay_thu.sh <số giây> [BIẾN=giá trị ...]   ví dụ: wsl_chay_thu.sh 60 DARKSOULS_TRACE=1
# File chạy: biến DS_CHAY, không thì bản dựng gần nhất của wsl_dung_game.sh.
# Đường dẫn game: biến DS_GAME, không thì dòng đầu của duong_dan_game.txt đặt cạnh thư mục repo.
# Thư mục game được gắn CHỈ ĐỌC; mọi thứ game ghi nằm ở /root/ds/chay.
set -euo pipefail
goc="$(cd "$(dirname "$0")/../../.." && pwd)"; lam=/root/ds; giay="${1:-60}"; shift || true
nguon="${DS_GAME:-$(wslpath "$(head -1 "$goc/duong_dan_game.txt" | tr -d '\r')")}"
mkdir -p "$lam/game_ro" "$lam/chay/anh" "$lam/chay/data"
if ! mountpoint -q "$lam/game_ro"; then mount --bind "$nguon" "$lam/game_ro"; mount -o remount,bind,ro "$lam/game_ro"; fi
if touch "$lam/game_ro/.thu" 2>/dev/null; then echo "Thư mục game chưa ở chế độ chỉ đọc, dừng."; rm -f "$lam/game_ro/.thu"; exit 1; fi
rm -f "$lam"/chay/anh/*
cd "$lam/chay"
set +e
env XDG_DATA_HOME="$lam/chay/data" SDL_AUDIODRIVER=dummy VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json \
  DARKSOULS_SHOT_DIR="$lam/chay/anh" "$@" \
  timeout -s INT -k 5 "$giay" xvfb-run -a -s "-screen 0 1280x720x24" \
  "${DS_CHAY:-$lam/build/game/darksouls}" --game-dir "$lam/game_ro" --fmodex "$goc/data/exe/unpacked/fmodex.dll" > "$lam/chay/log.txt" 2>&1
echo "mã thoát: $?"; tail -n "${DONG:-40}" "$lam/chay/log.txt" | cut -c1-300; ls "$lam/chay/anh" | tail -5
