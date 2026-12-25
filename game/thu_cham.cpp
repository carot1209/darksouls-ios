// Chỉ có ở bản PC: DARKSOULS_CHAM_THU=<tệp> thay tay cầm thử của runtime bằng nút trên màn hình, để các kịch bản sẵn có
// (DARKSOULS_INPUT_LIVE: `pad`, `stick`) đi qua đúng đường của iPhone. Dòng thêm vào <tệp> được làm ngay:
//   vuot <dx> <dy> <giây kéo> [giây giữ yên]   một ngón vuốt, tính bằng điểm màn hình; in góc camera trước và sau
//   chua <tên nút 0..15>                       chạm và nhả ngay lập tức
#include <SDL3/SDL_gamepad.h>

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

#include "cham.h"
#include "runtime/hle/input_state.h"
#include "runtime/log.h"
#include "runtime/runtime.h"

using namespace std::chrono_literals;

static void Nut(int sdl, bool xuong) {
  static constexpr int k[][2] = {
      {SDL_GAMEPAD_BUTTON_SOUTH, cham::A}, {SDL_GAMEPAD_BUTTON_EAST, cham::B}, {SDL_GAMEPAD_BUTTON_WEST, cham::X},
      {SDL_GAMEPAD_BUTTON_NORTH, cham::Y}, {SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, cham::LB},
      {SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, cham::RB}, {SDL_GAMEPAD_BUTTON_LEFT_STICK, cham::L3},
      {SDL_GAMEPAD_BUTTON_RIGHT_STICK, cham::R3}, {SDL_GAMEPAD_BUTTON_DPAD_UP, cham::LEN},
      {SDL_GAMEPAD_BUTTON_DPAD_DOWN, cham::XUONG}, {SDL_GAMEPAD_BUTTON_DPAD_LEFT, cham::TRAI},
      {SDL_GAMEPAD_BUTTON_DPAD_RIGHT, cham::PHAI}, {SDL_GAMEPAD_BUTTON_START, cham::START},
      {SDL_GAMEPAD_BUTTON_BACK, cham::BACK}};
  for (const auto& [a, b] : k)
    if (a == sdl) cham::Nhan(cham::Nut(b), xuong);
}
static void Can(int truc, int16_t v) {
  static float x, y;
  if (truc == SDL_GAMEPAD_AXIS_LEFTX) x = v / 32767.0f;
  if (truc == SDL_GAMEPAD_AXIS_LEFTY) y = -v / 32767.0f;
  cham::CanTrai(x, y);
  if (truc == SDL_GAMEPAD_AXIS_LEFT_TRIGGER) cham::Nhan(cham::LT, v > 8000);
  if (truc == SDL_GAMEPAD_AXIS_RIGHT_TRIGGER) cham::Nhan(cham::RT, v > 8000);
}

static void Goc(const char* ten) {
  using recomp::Rd32;
  // Tốc độ và góc gốc của camera: phải về như cũ sau mỗi lần vuốt.
  if (float t[3]; cham::GocCamera(&t[0], &t[1])) {
    const recomp::gaddr c = Rd32(Rd32(0x0137D6DC) + 0x3C), f = Rd32(c + 0x60);
    const uint32_t u[3] = {Rd32(f + 0x204), Rd32(f + 0x228), Rd32(f + 0x230)};
    std::memcpy(t, u, sizeof t);
    recomp::WarnF("chạm: tốc %.4f %.4f góc %.4f, khoá mục tiêu %d, kiểu %u\n", t[0], t[1], t[2], recomp::Rd8(Rd32(0x0137D6C8) + 0x1020), Rd32(c + 0x74));
  }
  float n = 0, d = 0;
  int nhan, doc, buoc;
  const bool co = cham::GocCamera(&n, &d);
  cham::Dem(&nhan, &doc, &buoc);
  recomp::WarnF("chạm: %s: camera theo sau %d, ngang %.2f dọc %.2f độ; bước %d, game hỏi %d lần, bấm %d\n", ten, co,
                n * 180 / M_PI, d * 180 / M_PI, buoc, doc, nhan);
}
static void ChoBuoc(int n) {
  int a, b, dau, nay;
  cham::Dem(&a, &b, &dau);
  for (int i = 0; i < 4000; i++) {
    cham::Dem(&a, &b, &nay);
    if (nay - dau >= n) return;
    std::this_thread::sleep_for(5ms);
  }
}

void ThuCham() {
  const char* tep = std::getenv("DARKSOULS_CHAM_THU");
  if (!tep || !*tep) return;
  cham::Bat([](float a, float b) { recomp::WarnF("chạm: game rung %.2f %.2f\n", a, b); });
  recomp::SetTestPadHooks({&Nut, &Can});
  std::thread([p = std::string(tep)] {
    long doc = 0;
    for (;; std::this_thread::sleep_for(50ms)) {
      FILE* f = std::fopen(p.c_str(), "r");
      if (!f) continue;
      std::fseek(f, doc, SEEK_SET);
      char dong[256];
      while (std::fgets(dong, sizeof dong, f)) {
        doc = std::ftell(f);
        float dx, dy, keo, giu = 0;
        int nut;
        if (std::sscanf(dong, "vuot %f %f %f %f", &dx, &dy, &keo, &giu) >= 3) {
          Goc("trước");
          const int n = std::max(1, int(keo * 60));
          const void* ngon = dong;
          cham::VuotXuong(ngon, 500, 200);
          for (int i = 1; i <= n; i++) {
            std::this_thread::sleep_for(16667us);
            cham::VuotDi(ngon, 500 + dx * i / n, 200 + dy * i / n);
          }
          std::this_thread::sleep_for(std::chrono::duration<float>(giu));
          cham::VuotNha(ngon);
          ChoBuoc(12);
          Goc(dong);
        } else if (std::sscanf(dong, "chua %d", &nut) == 1) {
          cham::Nhan(cham::Nut(nut), true);
          cham::Nhan(cham::Nut(nut), false);
          ChoBuoc(4);
          Goc(dong);
        }
      }
      std::fclose(f);
    }
  }).detach();
}
