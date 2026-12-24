// Bản chạy thử trên PC. Cấu hình của game ở chay_game.cpp.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "chay_game.h"

int main(int argc, char** argv) {
  std::string game_dir, fmodex;
  if (const char* e = std::getenv("DARKSOULS_GAME_DIR")) game_dir = e;
  for (int i = 1; i < argc; i++) {
    if (!std::strcmp(argv[i], "--game-dir") && i + 1 < argc) {
      game_dir = argv[++i];
    } else if (!std::strcmp(argv[i], "--fmodex") && i + 1 < argc) {
      fmodex = argv[++i];
    } else {
      std::fprintf(stderr, "cách dùng: %s --game-dir <thư mục game> --fmodex <fmodex.dll đã gỡ nén>\n", argv[0]);
      return 2;
    }
  }
  return ChayGame(game_dir, fmodex);
}
