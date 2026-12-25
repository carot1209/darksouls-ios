// Nút trên màn hình, phần không dính tới giao diện. Xem cham.h.
//
// Camera: game chỉ hiểu "gạt cần bao nhiêu thì quay nhanh bấy nhiêu", dưới 37% cần thì đứng im, hết cỡ được 120-240 độ
// mỗi giây. Vuốt mà giả làm cần thì vừa ì vừa hụt. Nên khi camera theo sau nhân vật đang chạy, mỗi bước game: gạt cần
// hết cỡ, đồng thời đặt tốc độ quay của camera sao cho bước đó quay đúng bằng quãng ngón tay vừa đi. Đường tính của
// game vẫn nguyên: chặn góc, va chạm tường. Ngón tay nhấc lên thì trả các tốc độ gốc về chỗ cũ.
// Lúc khoá mục tiêu, vuốt ngang là một cái gạt cần để đổi mục tiêu. Chỗ khác (ngắm cung, ống nhòm, menu) thì giả làm cần.
#include "cham.h"

#include <SDL3/SDL_gamepad.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <mutex>

#include "runtime/hle/xinput.h"
#include "runtime/log.h"
#include "runtime/runtime.h"

namespace cham {

float g_toc_xoay = 1;
bool g_giu_de_quay = true;

namespace {

using namespace recomp;

constexpr float kDo = float(M_PI / 180);
constexpr float kNgang = 0.35f * kDo, kDoc = 0.25f * kDo;  // góc quay cho mỗi điểm màn hình ngón tay đi
constexpr float kBuoc = 1.0f / 30;                         // một bước game
constexpr float kTra = 0.75f;      // mỗi bước trả 75% quãng còn nợ: nhịp chạm 60 Hz lẫn vào nhịp game 30 Hz vẫn êm
constexpr float kToiDa = 25 * kDo; // một bước không quay quá chừng này
constexpr float kYen = 0.20f;      // giữ yên bằng này giây thì bắt đầu quay tiếp
constexpr float kGiuTu = 40, kGiuHet = 130;   // lệch khỏi chỗ đặt ngón bao nhiêu điểm thì quay tiếp, và quay nhanh nhất
constexpr float kGiuToc = 140 * kDo;          // nhanh nhất khi giữ, mỗi giây
constexpr float kGat = 32, kGatNua = 90;      // khoá mục tiêu: vuốt ngang bao nhiêu điểm là một cái gạt, và cái kế tiếp

double Gio() {
  using namespace std::chrono;
  return duration<double>(steady_clock::now().time_since_epoch()).count();
}

struct Ngon {
  const void* ma = nullptr;
  float dau, x, y, moc;  // chỗ đặt ngón (ngang); chỗ hiện tại; mốc để xem ngón có đang yên không
  double yen;            // từ lúc nào ngón đứng yên
  bool giu_quay;
};

std::mutex g_khoa;
bool g_giu[SO_NUT];
uint8_t g_chot[SO_NUT];  // vừa bấm: còn phải cho game thấy thêm mấy bước nữa, để chạm thật nhanh cũng không mất nút
float g_lx, g_ly;
Ngon g_ngon[4];
float g_no[2];           // góc còn nợ camera, radian: ngang, dọc (xuống là dương)
float g_gat;             // quãng ngang tích lại để đổi mục tiêu, điểm
int g_gat_con, g_gat_chieu;
bool g_gat_roi;
void (*g_rung)(float, float);

// ---------- camera của game ----------
constexpr gaddr kQuanLy = 0x0137D6DC;                       // [đó]+3C là ChrCam, +60 của nó là ChrExFollowCam
constexpr uint32_t kChrCam = 0x01172B64, kTheoSau = 0x01174114;  // bảng ảo của hai lớp, để chắc không đọc nhầm
constexpr gaddr kKieu = 0x74;                               // ChrCam: 0 theo sau, 1 đang chuyển về theo sau, còn lại là ngắm
constexpr gaddr kBoKhoa = 0x0137D6C8, kDangKhoa = 0x1020;    // bộ giữ mục tiêu: byte khác 0 là đang khoá. Cờ cùng nghĩa ở
                                                            // camera (+260) chỉ bật giữa một bước, đọc từ ngoài luôn thấy 0
constexpr gaddr kGocDoc = 0x140, kGocNgang = 0x144;
constexpr gaddr kTocDoc[4] = {0x204, 0x20C, 0x21C, 0x224}, kTocNgang[4] = {0x208, 0x210, 0x220, 0x228};

// Cần nghiêng về phía ngang quá góc này thì game tự kéo góc dọc về mức nó muốn và quay nhanh dần. 0: không bao giờ.
constexpr gaddr kGocTuCan = 0x230;

gaddr DocNho(gaddr p) { return g_proc->mem.IsCommitted(p) ? Rd32(p) : 0; }
gaddr CamTheoSau() {
  const gaddr q = DocNho(kQuanLy), c = q ? DocNho(q + 0x3C) : 0;
  if (!c || DocNho(c) != kChrCam || DocNho(c + kKieu) > 1) return 0;
  const gaddr f = DocNho(c + 0x60);
  return f && DocNho(f) == kTheoSau && g_proc->mem.IsCommitted(f + kGocTuCan) ? f : 0;
}
bool DangKhoa() {
  const gaddr m = DocNho(kBoKhoa);
  return m && g_proc->mem.IsCommitted(m + kDangKhoa) && Rd8(m + kDangKhoa);
}
void WrF(gaddr a, float f) { uint32_t u; std::memcpy(&u, &f, 4); Wr32(a, u); }

gaddr g_da_sua;       // camera đang mang tốc độ của ta
uint32_t g_goc[9];
void DatToc(gaddr f, float ngang, float doc) {
  if (g_da_sua != f) {
    for (int i = 0; i < 4; i++) g_goc[i] = Rd32(f + kTocNgang[i]), g_goc[4 + i] = Rd32(f + kTocDoc[i]);
    g_goc[8] = Rd32(f + kGocTuCan);
    g_da_sua = f;
  }
  Wr32(f + kGocTuCan, 0);
  for (int i = 0; i < 4; i++) WrF(f + kTocNgang[i], ngang), WrF(f + kTocDoc[i], doc);
}
void TraToc() {
  // Chỉ trả khi vẫn là camera đó: nạp màn khác thì chỗ nhớ này đã thành thứ khác.
  if (g_da_sua && CamTheoSau() == g_da_sua) {
    Wr32(g_da_sua + kGocTuCan, g_goc[8]);
    for (int i = 0; i < 4; i++) Wr32(g_da_sua + kTocNgang[i], g_goc[i]), Wr32(g_da_sua + kTocDoc[i], g_goc[4 + i]);
  }
  g_da_sua = 0;
}

int16_t Truc(float v) { return int16_t(std::lround(std::clamp(v, -1.0f, 1.0f) * 32767)); }

// Cần phải của bước này, đã giữ g_khoa.
void TinhCanPhai(float* rx, float* ry) {
  *rx = *ry = 0;
  const double gio = Gio();
  for (const Ngon& n : g_ngon) {
    const float lech = n.ma ? n.x - n.dau : 0, a = std::fabs(lech);
    if (g_giu_de_quay && n.giu_quay && a > kGiuTu && gio - n.yen > kYen)
      g_no[0] += std::copysign(std::min((a - kGiuTu) / (kGiuHet - kGiuTu), 1.0f), lech) * kGiuToc * kBuoc;
  }
  const gaddr f = CamTheoSau();
  if (f && DangKhoa()) {
    TraToc();
    g_no[0] = g_no[1] = 0;
    if (!g_gat_con && std::fabs(g_gat) > (g_gat_roi ? kGatNua : kGat)) {
      g_gat_con = 3, g_gat_chieu = g_gat > 0 ? 1 : -1;
      g_gat = 0, g_gat_roi = true;
    }
    if (g_gat_con) *rx = float(g_gat_chieu), g_gat_con--;
    return;
  }
  g_gat_con = 0;
  float d[2];
  for (int i = 0; i < 2; i++) {
    d[i] = std::fabs(g_no[i]) < 0.02f * kDo ? g_no[i] : g_no[i] * kTra;
    d[i] = std::clamp(d[i], -kToiDa, kToiDa);
    g_no[i] = std::clamp(g_no[i] - d[i], -kToiDa, kToiDa);
  }
  if (!d[0] && !d[1]) return TraToc();
  if (f) {
    // Cần gạt chéo hết cỡ được game rút về độ dài 1, mỗi trục còn 0,7071: nhân bù lại.
    const float bu = d[0] && d[1] ? float(M_SQRT2) : 1;
    DatToc(f, std::fabs(d[0]) * bu / kBuoc, std::fabs(d[1]) * bu / kBuoc);
    *rx = d[0] ? std::copysign(1.0f, d[0]) : 0;
    *ry = d[1] ? std::copysign(1.0f, d[1]) : 0;
    return;
  }
  TraToc();
  auto can = [](float g) {  // 12 độ mỗi bước trở lên là gạt hết cần; dưới 37% game không nhận
    return g ? std::copysign(0.38f + 0.62f * std::min(std::fabs(g) / (12 * kDo), 1.0f), g) : 0;
  };
  *rx = can(d[0]);
  *ry = can(d[1]);
}

hle::PadState g_ra;     // trạng thái của bước này
double g_luc_tinh;
int g_so_doc, g_so_tinh, g_so_nhan;

bool Doc(hle::PadState* out) {
  std::lock_guard<std::mutex> l(g_khoa);
  const double gio = Gio();
  g_so_doc++;
  // Game hỏi nhiều lần trong một bước (XInput rồi DirectInput): mọi lần trong bước nhận cùng một câu trả lời.
  if (gio - g_luc_tinh > 0.004) {
    g_luc_tinh = gio;
    g_so_tinh++;
    static constexpr int kSdl[SO_NUT] = {
        SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_EAST, SDL_GAMEPAD_BUTTON_WEST, SDL_GAMEPAD_BUTTON_NORTH,
        SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, -1, -1,
        SDL_GAMEPAD_BUTTON_LEFT_STICK, SDL_GAMEPAD_BUTTON_RIGHT_STICK, SDL_GAMEPAD_BUTTON_DPAD_UP,
        SDL_GAMEPAD_BUTTON_DPAD_DOWN, SDL_GAMEPAD_BUTTON_DPAD_LEFT, SDL_GAMEPAD_BUTTON_DPAD_RIGHT,
        SDL_GAMEPAD_BUTTON_START, SDL_GAMEPAD_BUTTON_BACK};
    g_ra = {};
    for (int i = 0; i < SO_NUT; i++) {
      const bool xuong = g_giu[i] || g_chot[i];
      if (g_chot[i]) g_chot[i]--;
      if (kSdl[i] >= 0) g_ra.button[kSdl[i]] = xuong;
      else g_ra.axis[i == LT ? SDL_GAMEPAD_AXIS_LEFT_TRIGGER : SDL_GAMEPAD_AXIS_RIGHT_TRIGGER] = xuong ? 32767 : 0;
    }
    g_ra.axis[SDL_GAMEPAD_AXIS_LEFTX] = Truc(g_lx);
    g_ra.axis[SDL_GAMEPAD_AXIS_LEFTY] = Truc(-g_ly);
    float rx, ry;
    TinhCanPhai(&rx, &ry);
    g_ra.axis[SDL_GAMEPAD_AXIS_RIGHTX] = Truc(rx);
    g_ra.axis[SDL_GAMEPAD_AXIS_RIGHTY] = Truc(ry);
  }
  *out = g_ra;
  return true;
}

void Rung(uint16_t trai, uint16_t phai) {
  if (g_rung) g_rung(trai / 65535.0f, phai / 65535.0f);
}

Ngon* Tim(const void* ma) {
  for (Ngon& n : g_ngon)
    if (n.ma == ma) return &n;
  return nullptr;
}

}  // namespace

void Bat(void (*rung)(float, float)) {
  g_rung = rung;
  hle::SetScreenPad({&Doc, &Rung});
}
bool DangDung() { return hle::ScreenPadInUse(); }
void Dem(int* nhan, int* doc, int* buoc) {
  std::lock_guard<std::mutex> l(g_khoa);
  *nhan = g_so_nhan, *doc = g_so_doc, *buoc = g_so_tinh;
}
bool GocCamera(float* ngang, float* doc) {
  const gaddr f = CamTheoSau();
  if (!f) return false;
  const uint32_t a = Rd32(f + kGocNgang), b = Rd32(f + kGocDoc);
  std::memcpy(ngang, &a, 4), std::memcpy(doc, &b, 4);
  return true;
}

void Nhan(Nut n, bool xuong) {
  std::lock_guard<std::mutex> l(g_khoa);
  if (xuong && !g_giu[n]) g_chot[n] = 2, g_so_nhan++;
  g_giu[n] = xuong;
}
void CanTrai(float x, float y) {
  std::lock_guard<std::mutex> l(g_khoa);
  g_lx = x, g_ly = y;
}
void NhaHet() {
  std::lock_guard<std::mutex> l(g_khoa);
  std::fill(std::begin(g_giu), std::end(g_giu), false);
  std::fill(std::begin(g_chot), std::end(g_chot), 0);
  g_lx = g_ly = g_no[0] = g_no[1] = g_gat = 0;
  for (Ngon& n : g_ngon) n = {};
  TraToc();  // sau đây có thể là tay cầm thật, hàm Doc không được gọi nữa
}

void VuotXuong(const void* ngon, float x, float y, bool giu_quay) {
  std::lock_guard<std::mutex> l(g_khoa);
  Ngon* n = Tim(ngon);
  if (!n) n = Tim(nullptr);
  if (!n) return;
  *n = {ngon, x, x, y, x, Gio(), giu_quay};
  g_gat = 0, g_gat_roi = false;
}
void VuotDi(const void* ngon, float x, float y) {
  std::lock_guard<std::mutex> l(g_khoa);
  Ngon* n = ngon ? Tim(ngon) : nullptr;
  if (!n) return;
  g_no[0] += (x - n->x) * kNgang * g_toc_xoay;
  g_no[1] += (y - n->y) * kDoc * g_toc_xoay;
  g_gat += x - n->x;
  n->x = x, n->y = y;
  if (std::fabs(x - n->moc) > 5) n->moc = x, n->yen = Gio();
  // Vuốt xa thì chỗ đặt ngón chạy theo: muốn quay ngược lại chỉ cần kéo về một đoạn ngắn.
  n->dau = std::clamp(n->dau, x - kGiuHet, x + kGiuHet);
}
void VuotNha(const void* ngon) {
  std::lock_guard<std::mutex> l(g_khoa);
  if (Ngon* n = ngon ? Tim(ngon) : nullptr) *n = {};
}

}  // namespace cham
