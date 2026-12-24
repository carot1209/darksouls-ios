// Nhịp khung hình khi máy không vẽ kịp 30 khung mỗi giây.
//
// Mỗi bước của game (di chuyển, đánh, hoạt ảnh) là đúng 1/30 giây, vẽ hay không vẽ. Bản gốc (lớp FrpgFlipper_30FPS):
// khung xong sau giờ hẹn, dù chỉ 0,1 ms, bị giữ lại một nhịp rồi mới hiện, và bước kế không được vẽ. Máy cần 34 ms cho
// một khung là rơi thẳng từ 30 xuống 15 khung/giây. Ở đây:
//   - khung trễ hiện ngay ở nhịp màn hình kế tiếp;
//   - phần trễ ghi thành nợ. Bước sau tới sớm thì trả dần, nên game vẫn chạy đúng 30 bước/giây;
//   - chỉ khi nợ đủ một bước (33,3 ms) mới bỏ vẽ một bước, và chỉ khi luồng chính còn sức chạy bù. Luồng chính đã hết
//     sức thì bỏ vẽ không nhanh hơn, chỉ mất hình.
//
// DARKSOULS_NHIP: 0 như bản gốc, 1 như trên (mặc định), 2 không bao giờ bỏ vẽ (nặng thì game chậm lại).
// DARKSOULS_CHAM_VE=ms: mỗi khung vẽ chậm thêm chừng đó, để thử trên PC.
#include <cstdint>
#include <cstdlib>
#include <utility>

#include "runtime/log.h"
#include "runtime/platform.h"
#include "runtime/runtime.h"
#include "runtime/watchdog.h"
#include "runtime/x87.h"

#ifdef __APPLE__
int MucNong();  // ios/vo/main.mm: 0 mát, 1 ấm, 2 nóng (máy bắt đầu giảm tốc), 3 rất nóng
#else
static int MucNong() { return 0; }
#endif

namespace recomp::gen {
void f_00645A00(Ctx& c);         // số nhịp 1/60 giây đã qua, theo QueryPerformanceCounter
void f_00646510_lifted(Ctx& c);  // hàm gốc: chép hình ra khung đệm sau, chờ tới giờ hẹn, Present
}  // namespace recomp::gen

#ifdef DS_THU
void ThuNoiTuyen(recomp::Ctx& c, int lan);  // thu_noi_tuyen.cpp
#endif

namespace {

using namespace recomp;

// Đối tượng giữ nhịp của game: nhịp hẹn của khung sắp hiện; khung này trễ; bước kế không vẽ.
constexpr gaddr kHen = 0x50, kTre = 0x54, kBo = 0x55;
constexpr int kBuoc = 2;       // nhịp 1/60 giây của một bước game
constexpr int kNoToiDa = 3;    // nợ nhiều hơn thì xoá: đoạn khựng dài không được trả bằng cách tua nhanh
constexpr int kLech = 6;       // lệch quá mức này là vừa đổi cảnh hay vừa bật lại: hẹn lại từ đầu
constexpr double kConSucMs = 28;  // luồng chính dùng dưới mức này mỗi bước thì bỏ vẽ một bước mới bù được nợ

int SoNguyen(const char* ten, int mac_dinh) {
  const char* e = std::getenv(ten);
  return e && *e ? std::atoi(e) : mac_dinh;
}

int Nhip(Ctx& c, gaddr t) {
  c.esp -= 4;
  Wr32(c.esp, 0x0064662B);
  c.ecx = t;
  gen::f_00645A00(c);
  return int(c.eax);
}

// CPU của một luồng mỗi bước, trung bình 8 bước gần nhất: hệ điều hành chỉ cộng giờ của luồng đang chạy từng đợt.
struct MoiBuoc {
  uint64_t cu[8] = {};
  unsigned n = 0;
  double Them(uint64_t ns) {
    const uint64_t dau = cu[n % 8];
    cu[n++ % 8] = ns;
    return n > 8 ? double(ns - dau) / 8e6 : 0;
  }
};

struct ThongKe {
  uint64_t tu = 0, cpu_chinh = 0, cpu_ve = 0;
  unsigned buoc = 0, hien = 0, bo = 0, tre = 0;
  int no_max = 0;
  void Buoc(uint64_t chinh, uint64_t ve) {
    const uint64_t gio = platform::MonotonicNs();
    if (!tu) *this = {gio, chinh, ve};
    buoc++;
    if (gio - tu < 10000000000u) return;
    const double s = double(gio - tu) / 1e9;
    WarnF("nhịp: %.1f bước/giây (%.0f%% tốc độ), hiện %.1f khung/giây, bỏ vẽ %u, trễ %u, nợ nhiều nhất %d/60 giây; "
          "mỗi bước luồng chính %.1f ms, luồng vẽ %.1f ms\n",
          buoc / s, buoc / s / 0.3, hien / s, bo, tre, no_max, double(chinh - cpu_chinh) / 1e6 / buoc,
          double(ve - cpu_ve) / 1e6 / buoc);
    // Đường x87 nhanh (--x87-fast): số lần mỗi bước phải xoay thanh ghi, đổi dạng số, hay rơi về đường chậm.
    const x87::run::FixCounts x = x87::run::TakeFixCounts();
    WarnF("nhịp: máy nóng mức %d; x87 mỗi bước: xoay %.0f, đổi dạng %.0f, chậm %.0f + %.0f\n", MucNong(),
          double(x.renamed) / buoc, double(x.converted) / buoc, double(x.mode) / buoc, double(x.other) / buoc);
#ifdef DS_THU
    // Đồng hồ thời gian chơi trong save (ms), để đối chiếu tốc độ game với đồng hồ thật.
    static uint32_t cu = 0;
    if (const uint32_t p = Rd32(0x01378700)) {
      const uint32_t choi = Rd32(p + 0x68);
      WarnF("nhịp: giờ chơi +%.2f giây trong %.2f giây thật, %.3f ms mỗi bước\n", int32_t(choi - cu) / 1e3, s,
            double(int32_t(choi - cu)) / buoc);
      cu = choi;
    }
#endif
    *this = {gio, chinh, ve};
  }
};

void GiaCham(int ms) {
  const uint64_t het = platform::MonotonicNs() + uint64_t(ms) * 1000000u;
  while (platform::MonotonicNs() < het) {}
}

}  // namespace

namespace recomp::gen {

// int Hien(this, thiết bị, hình, thông tin): đưa khung vừa vẽ ra màn. Trả 2: bước kế không vẽ. ret 12.
void f_00646510(Ctx& c) {
  static const int kieu = SoNguyen("DARKSOULS_NHIP", 1), cham_ve = SoNguyen("DARKSOULS_CHAM_VE", 0);
  static MoiBuoc chinh;
  static ThongKe tk;
  static bool khong_ve = false;  // bước này đã bỏ vẽ (lần trước trả 2)
  const gaddr t = c.ecx;
  const uint32_t esp = c.esp;
  const bool ve = !khong_ve;
  if (cham_ve && ve) GiaCham(cham_ve);
#ifdef DS_THU
  static int thu = SoNguyen("DARKSOULS_THU_NOI_TUYEN", 0);
  if (const int n = std::exchange(thu, 0)) {
    Ctx rieng = c;
    ThuNoiTuyen(rieng, n);
  }
#endif

  const uint64_t cpu_chinh = MainGuestThreadCpuNs();
  const double chinh_ms = chinh.Them(cpu_chinh);
  if (kieu == 0) {
    f_00646510_lifted(c);
    khong_ve = c.eax == 2 && ve;
    tk.hien += ve;
    tk.bo += !ve;
    tk.Buoc(cpu_chinh, ThisThreadCpuNs());
    return;
  }

  const int hen = int(Rd32(t + kHen));
  int no = Nhip(c, t) - hen;
  tk.tre += no >= 0 && ve;
  c.ecx = t;
  if (!ve && no >= 0) {  // hình trước đã trên màn và không còn gì phải chờ
    c.esp = esp + 16;
  } else {
    Wr8(t + kTre, 0);
    Wr8(t + kBo, 1);  // hàm gốc: trễ thì Present ngay, đừng giữ lại
    f_00646510_lifted(c);
    tk.hien += ve;
  }
  tk.bo += !ve;

  const int gio = Nhip(c, t);
  no = gio - hen;
  if (no > tk.no_max && no < kLech) tk.no_max = no;
  khong_ve = kieu == 1 && ve && no >= kBuoc && chinh_ms > 0 && chinh_ms < kConSucMs;
  int hen_moi = hen + kBuoc;
  if (no >= kLech || no <= -kLech) hen_moi = khong_ve ? gio : gio + kBuoc;  // bước bỏ vẽ khỏi phải chờ
  else if (no > kNoToiDa) hen_moi = gio - kNoToiDa + kBuoc;
  Wr32(t + kHen, uint32_t(hen_moi));
  Wr8(t + kTre, 0);
  Wr8(t + kBo, 0);
  tk.Buoc(cpu_chinh, ThisThreadCpuNs());
  c.eax = khong_ve ? 2 : 0;
}

}  // namespace recomp::gen
