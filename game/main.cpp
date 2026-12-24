// Dark Souls: Prepare to Die Edition, bản Steam (DARKSOULS.exe, SHA-256 67bcab51...), chạy bằng x86recomp.
//
// Dựa trên src/main.cpp của darksouls-mac (Copyright (c) 2026 aplaino, giấy phép MIT, xem LICENSE.darksouls-mac),
// vốn viết cho DATA.exe của bản GFWL. Khác biệt: exe và FMOD nằm ngay ở thư mục game; Steam thay cho Games for
// Windows Live; địa chỉ khởi động luồng của exe này.
#include <sys/stat.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "runtime/log.h"
#include "runtime/platform.h"
#include "runtime/runtime.h"

namespace {

// _threadstartex của thư viện C: mọi luồng game tạo bằng _beginthreadex bắt đầu ở đây. Game đặt vài luồng (cả luồng
// vẽ) ưu tiên thấp, trên máy Apple là lớp "utility": lệnh Sleep của bộ giữ nhịp khung hình thức trễ, khung 33 ms
// thành 66-80 ms. Không luồng nào của game được xuống dưới user-initiated.
constexpr recomp::gaddr kCrtThreadStart = 0x00AC1C2A;

bool ThreadQos(recomp::gaddr entry, uint64_t, recomp::platform::ThreadQos* out) {
  if (entry != kCrtThreadStart) return false;
  out->cls = recomp::platform::ThreadQos::kUserInitiated;
  return true;
}

}  // namespace

int main(int argc, char** argv) {
  std::string game_dir, game_args, fmodex;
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
  while (game_dir.size() > 1 && game_dir.back() == '/') game_dir.pop_back();
  if (const char* t = std::getenv("DARKSOULS_TRACE")) recomp::g_trace = *t && *t != '0';

  const std::string exe = game_dir + "/DARKSOULS.exe";
  struct stat st;
  if (game_dir.empty() || stat(exe.c_str(), &st) != 0) {
    std::fprintf(stderr, "không thấy %s\n", exe.c_str());
    return 2;
  }

  recomp::GameConfig game;
  game.id = "darksouls";
  game.guest_dir = "C:\\Program Files (x86)\\Steam\\steamapps\\common\\Dark Souls Prepare to Die Edition\\DATA";
  game.exe_name = "DARKSOULS.exe";
  // Game không chịu chạy dưới khoảng 1,5 GB, và tính cỡ bộ đệm theo số này.
  game.total_phys_mb = 4096;
  game.video_memory_mb = 1024;
#if defined(__APPLE__)
  setenv("DARKSOULS_GFX", "metal", 0);
#endif
  // Có tay cầm trong danh sách thì game đổi hình nút sang tay cầm; không cắm thì giữ hình bàn phím.
  game.pad_slot_without_pad = false;
  game.thread_qos = ThreadQos;
  // Exe gọi SteamAPI_RestartAppIfNecessary(0), để Steam tự biết đang chạy game nào.
  game.steam_app_id = 211420;
  // Khử răng cưa của game làm hình đen; menu mở bằng Escape thay vì End.
  game.profile_ints = {{"DisplaySettingFilter", "ForceDisableAA", 1}, {"KeyConfigMenuDisp", "MenuDisp", 0x1B}};
  // FMOD được dịch cùng exe. fmodex.dll nén bằng UPX, mã đã dịch là của bản gỡ nén.
  game.lifted_dlls = {{"fmodex.dll", 0, fmodex}, {"fmod_event.dll", 0x11000000}};
  return recomp::RunProcess(game, exe, game_dir, game_args);
}
