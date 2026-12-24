#pragma once
#include <string>

// Chạy game trong `game_dir` (thư mục có DARKSOULS.exe) tới khi thoát. `fmodex` là fmodex.dll đã gỡ nén.
int ChayGame(std::string game_dir, const std::string& fmodex);
