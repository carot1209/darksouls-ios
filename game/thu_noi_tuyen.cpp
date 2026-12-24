// Chỉ có trong bản PC. DARKSOULS_THU_NOI_TUYEN=<số lần>: so từng hàm trong noi_tuyen.h với mã gốc đã dịch, cùng đầu vào
// ngẫu nhiên, trên bộ nhớ của game đang chạy; in kết quả rồi chạy tiếp.
#include <bit>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <random>

#include "noi_tuyen.h"
#include "runtime/lifted.h"
#include "runtime/log.h"
#include "runtime/runtime.h"

namespace recomp::gen {
#define HAM(va) void f_##va(Ctx& c);
HAM(00403AC0) HAM(00407F50) HAM(004078D0) HAM(00421DE0) HAM(00421E70) HAM(00553700) HAM(005537E0) HAM(00AC0B20)
HAM(00AC2390) HAM(00AC6A75)
#undef HAM
}  // namespace recomp::gen

namespace {
using namespace recomp;
constexpr uint32_t kVung = 0x400;  // vùng dữ liệu của phép thử, ngăn xếp ở ngay dưới

struct Bo {
  std::mt19937_64 rng{20261225};
  uint32_t vung;  // địa chỉ trong bộ nhớ game, chia hết cho 16
  int lan;

  float So() {
    static const float dac_biet[] = {0.f, -0.f, 1.f, -1.f, INFINITY, -INFINITY, NAN, 1e-40f, 3.4e38f, 1e-38f};
    if (rng() % 16 == 0) return dac_biet[rng() % 10];
    const uint32_t v = uint32_t(rng());
    if (rng() % 4 == 0) return std::bit_cast<float>(v);  // mọi mẫu bit
    return std::ldexp(float(int32_t(v)) / 2147483648.f, int(rng() % 24) - 8);
  }
  // Hai kết quả giống nhau từng bit, riêng NaN chỉ cần cùng là NaN.
  static bool Giong(const uint8_t* a, const uint8_t* b, uint32_t n, bool so_thuc) {
    for (uint32_t i = 0; i < n; i += 4) {
      float x, y;
      std::memcpy(&x, a + i, 4);
      std::memcpy(&y, b + i, 4);
      if (std::memcmp(a + i, b + i, 4) && !(so_thuc && std::isnan(x) && std::isnan(y))) return false;
    }
    return true;
  }

  // dat: đặt thanh ghi và tham số cho một lần thử.
  template <class Goc, class Noi, class Dat>
  void Thu(Ctx& that, const char* ten, bool so_thuc, bool edx_ra, Goc goc, Noi noi, Dat dat) {
    int sai = 0;
    uint8_t* const B = g_guest_base;
    static uint8_t truoc[kVung], sau[kVung];
    for (int k = 0; k < lan; k++) {
      Ctx c = that;
      for (uint32_t i = 0; i < kVung; i += 4) {
        const float v = So();
        std::memcpy(truoc + i, &v, 4);
        if (rng() % 3 == 0 && i >= 0x100) std::memcpy(truoc + i, truoc + i % 0x100, 4);  // hai vùng hay bằng nhau
      }
      uint32_t ts[4] = {uint32_t(rng()), uint32_t(rng()), uint32_t(rng()), uint32_t(rng())};
      for (auto* r : {&c.eax, &c.ecx, &c.edx, &c.ebx, &c.ebp, &c.esi, &c.edi}) *r = uint32_t(rng());
      dat(c, ts);
      const uint32_t esp = vung - 0x100 - 4 * uint32_t(rng() % 4);
      const Ctx vao = c;
      std::memcpy(B + vung, truoc, kVung);
      std::memcpy(B + esp, ts, sizeof ts);
      Wr32(esp - 4, 0x00401000);
      c.esp = esp - 4;
      goc(c);
      std::memcpy(sau, B + vung, kVung);
      std::memcpy(B + vung, truoc, kVung);
      std::memcpy(B + esp, ts, sizeof ts);
      uint32_t a = vao.eax, cx = vao.ecx, d = vao.edx, b = vao.ebx, sp = esp, bp = vao.ebp, si = vao.esi, di = vao.edi;
      noi(B, a, cx, d, b, sp, bp, si, di);
      const bool dung = a == uint32_t(c.eax) && sp == uint32_t(c.esp) && b == uint32_t(c.ebx) &&
                        bp == uint32_t(c.ebp) && si == uint32_t(c.esi) && di == uint32_t(c.edi) &&
                        (!edx_ra || d == uint32_t(c.edx)) && Giong(sau, B + vung, kVung, so_thuc);
      if (!dung && sai++ < 3)
        WarnF("  %s lần %d: eax %08X/%08X esp %08X/%08X edx %08X/%08X\n", ten, k, uint32_t(c.eax), a, uint32_t(c.esp), sp,
              uint32_t(c.edx), d);
    }
    WarnF("thử nội tuyến %s: %d lần, sai %d\n", ten, lan, sai);
  }
};
}  // namespace

void ThuNoiTuyen(Ctx& c, int lan) {
  Bo bo{.vung = (uint32_t(c.esp) - 0x2000) & ~15u, .lan = lan};
  auto v4 = [&] { return bo.vung + 16 * uint32_t(bo.rng() % 40); };  // vectơ hay ma trận trong vùng thử
  auto khong_eax = [](Ctx&, uint32_t*) {};
#define SO(va, so_thuc, edx_ra, ...)                                                                                  \
  bo.Thu(c, #va, so_thuc, edx_ra, gen::f_##va,                                                                       \
         [](uint8_t* const B, uint32_t& eax, uint32_t& ecx, uint32_t& edx, uint32_t& ebx, uint32_t& esp, uint32_t& ebp, \
            uint32_t& esi, uint32_t& edi) { native::i_##va(B, eax, ecx, edx, ebx, esp, ebp, esi, edi); },            \
         __VA_ARGS__)
  SO(00407F50, true, false, [&](Ctx& r, uint32_t* t) { r.eax = v4(); t[0] = bo.rng() % 2 ? uint32_t(r.eax) ^ 0x100 : v4(); });
  SO(004078D0, true, false, [&](Ctx&, uint32_t* t) { t[0] = v4(); t[1] = v4(); t[2] = v4(); });
  SO(00421DE0, true, false, [&](Ctx& r, uint32_t* t) {
    // Kết quả trùng hẳn với một ma trận vào hoặc nằm rời: game không dùng hai ma trận gối nhau.
    const uint32_t m[3] = {bo.vung, bo.vung + 0x40, bo.vung + 0x80};
    r.esi = m[bo.rng() % 3], r.eax = m[bo.rng() % 3], t[0] = m[bo.rng() % 3];
  });
  SO(00421E70, true, false, [&](Ctx& r, uint32_t* t) {
    const uint32_t m[3] = {bo.vung, bo.vung + 0x40, bo.vung + 0x80};
    r.ecx = m[bo.rng() % 3], r.eax = m[bo.rng() % 3], t[0] = m[bo.rng() % 3];
  });
  SO(00553700, true, false, [&](Ctx&, uint32_t* t) { t[0] = v4(); t[1] = v4(); t[2] = v4(); t[3] = v4(); });
  SO(005537E0, true, false, [&](Ctx&, uint32_t* t) { t[0] = v4(); t[1] = v4(); t[2] = v4(); });
  SO(00403AC0, true, false, [&](Ctx&, uint32_t* t) { t[0] = v4(); t[1] = std::bit_cast<uint32_t>(bo.So()); });
  SO(00AC2390, false, true, [&](Ctx& r, uint32_t*) { if (bo.rng() % 2) r.ecx = uint32_t(r.ecx) & 0xFFFFFF7F; });
  SO(00AC0B20, false, false, [&](Ctx&, uint32_t* t) {
    t[2] = uint32_t(bo.rng() % 0x140);
    t[0] = bo.vung + uint32_t(bo.rng() % 0x200), t[1] = bo.vung + uint32_t(bo.rng() % 0x200);
  });
  SO(00AC6A75, false, true, khong_eax);
#undef SO
}
