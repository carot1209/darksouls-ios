// Xem do_nen.h.
#if defined(__APPLE__)
#define _XOPEN_SOURCE 700
#define _DARWIN_C_SOURCE
#endif
#include "do_nen.h"
#include "x86recomp/x87.h"

#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>

#include <algorithm>
#include <bit>
#include <cmath>
#include <exception>
#include <vector>

#if defined(__aarch64__)
#include <arm_neon.h>
#endif

#ifndef MAP_NORESERVE
#define MAP_NORESERVE 0
#endif

namespace {

constexpr int kDatCho = MAP_PRIVATE | MAP_ANON | MAP_NORESERVE;
constexpr uint64_t kGiB = 1ull << 30;

void in(GhiDong ghi, const char *mau, ...) __attribute__((format(printf, 2, 3)));
void in(GhiDong ghi, const char *mau, ...) {
    char b[400];
    va_list a;
    va_start(a, mau);
    vsnprintf(b, sizeof b, mau, a);
    va_end(a);
    ghi(b);
}

}  // namespace

uint64_t dn_ns(void) {
    struct timespec t;
#if defined(__APPLE__)
    clock_gettime(CLOCK_UPTIME_RAW, &t);
#else
    clock_gettime(CLOCK_MONOTONIC, &t);
#endif
    return uint64_t(t.tv_sec) * 1000000000ull + uint64_t(t.tv_nsec);
}

// ---------------------------------------------------------------- không gian địa chỉ

KetQuaDiaChi dn_dia_chi(GhiDong ghi) {
    KetQuaDiaChi k = {};
    k.trang_kb = double(sysconf(_SC_PAGESIZE)) / 1024;
    in(ghi, "Cỡ trang: %.0f KB", k.trang_kb);
    static const double cac_co[] = {16, 8, 7, 6, 5, 4.5, 4, 3.5, 3, 2.5, 2, 1.5};
    for (double gb : cac_co) {
        size_t n = size_t(gb * double(kGiB));
        void *p = mmap(nullptr, n, PROT_NONE, kDatCho, -1, 0);
        bool ok = p != MAP_FAILED;
        if (ok) munmap(p, n);
        in(ghi, "Đặt chỗ %.1f GB liền khối: %s", gb, ok ? "được" : "KHÔNG");
        if (ok && !(k.lon_nhat_gb > 0)) k.lon_nhat_gb = gb;
        if (gb == 4) k.duoc_4gb = ok;
        if (k.lon_nhat_gb > 0 && gb <= 4) break;
    }
    // Như GuestMemory::Reserve của runtime: giữ 4 GiB (hoặc cỡ lớn nhất được), rồi xem app còn bao nhiêu
    // chỗ cho mã, file ánh xạ, và texture của Metal.
    size_t giu = size_t((k.duoc_4gb ? 4.0 : k.lon_nhat_gb) * double(kGiB));
    uint8_t *nen = giu ? static_cast<uint8_t *>(mmap(nullptr, giu, PROT_NONE, kDatCho, -1, 0)) : nullptr;
    if (!giu || nen == MAP_FAILED) return k;
    std::vector<void *> khoi;
    constexpr size_t kKhoi = 256u << 20;
    while (khoi.size() < 256) {
        void *p = mmap(nullptr, kKhoi, PROT_NONE, kDatCho, -1, 0);
        if (p == MAP_FAILED) break;
        khoi.push_back(p);
    }
    k.con_lai_gb = double(khoi.size()) / 4;
    for (void *p : khoi) munmap(p, kKhoi);
    in(ghi, "Giữ %.1f GB rồi vẫn đặt thêm được %s%.2f GB", double(giu) / double(kGiB), khoi.size() == 256 ? "ít nhất " : "",
       k.con_lai_gb);
    // Mở và ghi vài vùng ở đầu, giữa, cuối.
    size_t mot = 16u << 20;
    int hong = 0;
    for (size_t o : {size_t(0x400000), giu / 2, giu - mot}) {
        if (mprotect(nen + o, mot, PROT_READ | PROT_WRITE)) {
            hong++;
            continue;
        }
        memset(nen + o, 0x5A, mot);
        // Trả lại như runtime trả: ánh xạ đè bằng vùng cấm.
        if (mmap(nen + o, mot, PROT_NONE, kDatCho | MAP_FIXED, -1, 0) == MAP_FAILED) hong++;
    }
    in(ghi, "Mở, ghi, trả lại 16 MB ở đầu/giữa/cuối vùng: %s", hong ? "CÓ LỖI" : "được");
    munmap(nen, giu);
    return k;
}

// ---------------------------------------------------------------- bắt lỗi truy cập

namespace {

uint8_t *g_vung;
size_t g_trang;
volatile int g_kieu;  // 1: mở trang rồi chạy lại lệnh; 2: chuyển thành ngoại lệ
volatile int g_so_lan;

struct LoiGia {
    int ma;
};

[[noreturn]] __attribute__((noinline)) void NemLoi() { throw LoiGia{42}; }

void XuLy(int, siginfo_t *si, void *uc) {
    uint8_t *a = static_cast<uint8_t *>(si->si_addr);
    if (!g_vung || a < g_vung || a >= g_vung + 4 * g_trang) _exit(91);
    g_so_lan = g_so_lan + 1;
    if (g_so_lan > 100) _exit(92);
    if (g_kieu == 1) {
        size_t o = size_t(a - g_vung) / g_trang * g_trang;
        mprotect(g_vung + o, g_trang, PROT_READ | PROT_WRITE);
        return;
    }
#if defined(__APPLE__) && defined(__aarch64__)
    // Bộ tháo ngăn xếp của Apple không đi qua khung tín hiệu: giả như lệnh lỗi đã gọi NemLoi. Thanh ghi lr
    // bị ghi đè, nên hàm gây lỗi phải có khung trên ngăn xếp, kể cả hàm lá (-mno-omit-leaf-frame-pointer).
    auto &ss = static_cast<ucontext_t *>(uc)->uc_mcontext->__ss;
    ss.__lr = ss.__pc + 4;
    ss.__pc = reinterpret_cast<uint64_t>(&NemLoi);
#else
    (void)uc;
    NemLoi();
#endif
}

__attribute__((noinline)) int Doc(volatile uint8_t *p) { return *p + 1; }

// Gọi qua con trỏ volatile, như mã đã dịch gọi nhau: trình biên dịch không suy ra được rằng Doc "không bao
// giờ ném" mà xoá khối catch.
int (*volatile g_doc)(volatile uint8_t *) = Doc;

__attribute__((noinline)) int ThuNem(volatile uint8_t *p) {
    try {
        return g_doc(p);
    } catch (const LoiGia &e) {
        return -e.ma;
    }
}

}  // namespace

int dn_bat_loi(GhiDong ghi) {
    g_trang = size_t(sysconf(_SC_PAGESIZE));
    g_vung = static_cast<uint8_t *>(mmap(nullptr, 4 * g_trang, PROT_NONE, kDatCho, -1, 0));
    if (g_vung == MAP_FAILED) {
        g_vung = nullptr;
        in(ghi, "Bắt lỗi: không xin được vùng thử");
        return 0;
    }
    // Ngăn xếp riêng cho tín hiệu, lớn như runtime dùng (bộ xử lý SEH của game chạy trên đó).
    size_t co = 16u << 20;
    void *nx = mmap(nullptr, co, PROT_READ | PROT_WRITE, kDatCho, -1, 0);
    stack_t ss = {}, ss_cu = {};
    ss.ss_sp = nx;
    ss.ss_size = co;
    int rs = sigaltstack(&ss, &ss_cu);
    struct sigaction sa = {}, cu1 = {}, cu2 = {};
    sa.sa_sigaction = XuLy;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_NODEFER;
    sigaction(SIGSEGV, &sa, &cu1);
    sigaction(SIGBUS, &sa, &cu2);
    int kq = 0;

    g_kieu = 1;
    g_so_lan = 0;
    int a = Doc(g_vung + 5);
    g_vung[2 * g_trang + 7] = 9;
    if (a == 1 && g_vung[2 * g_trang + 7] == 9 && g_so_lan == 2) kq |= 1;
    in(ghi, "Mở trang trong bộ xử lý lỗi: %s (sigaltstack %s)", kq & 1 ? "được" : "KHÔNG", rs ? "lỗi" : "ổn");

    // Giá của một lần bắt lỗi: khoá lại rồi chạm.
    uint64_t t = dn_ns();
    int lan = 0;
    for (int i = 0; i < 50; i++) {
        mprotect(g_vung, g_trang, PROT_NONE);
        g_so_lan = 0;
        lan += Doc(g_vung + 5) > 0;
    }
    in(ghi, "Một lần khoá trang + bắt lỗi + mở: %.1f µs", double(dn_ns() - t) / 1000 / std::max(lan, 1));

    g_kieu = 2;
    g_so_lan = 0;
    mprotect(g_vung, 4 * g_trang, PROT_NONE);
    int b = ThuNem(g_vung + 5), c = ThuNem(g_vung + g_trang);
    if (b == -42 && c == -42) kq |= 2;
    in(ghi, "Biến lỗi thành ngoại lệ C++: %s", kq & 2 ? "được" : "KHÔNG");

    sigaction(SIGSEGV, &cu1, nullptr);
    sigaction(SIGBUS, &cu2, nullptr);
    if (ss_cu.ss_flags & SS_DISABLE) ss_cu.ss_size = std::max(ss_cu.ss_size, size_t(MINSIGSTKSZ));
    sigaltstack(&ss_cu, nullptr);
    munmap(nx, co);
    munmap(g_vung, 4 * g_trang);
    g_vung = nullptr;
    return kq;
}

// ---------------------------------------------------------------- CPU

const char *const dn_ten_cpu[DN_SO_PHEP_CPU] = {
    "số nguyên + rẽ nhánh khó đoán", "gọi hàm qua con trỏ, thanh ghi trong bộ nhớ", "double nối tiếp có kiểm khoảng (x87)",
    "vector 4 số thực (SSE)",        "đuổi con trỏ trong 32 MB",                   "chép bộ nhớ, ns mỗi KB",
    "x87 24 bit, đường số nguyên đang có",         "x87 53 bit, đường double đang có",
    "x87 24 bit, thử bằng float"};

namespace {

// Giống Ctx của mã đã dịch: mỗi thanh ghi khách một ô 8 byte.
struct NguCanh {
    alignas(8) uint32_t r[16];
    double st[8];
};
typedef void (*Ham)(NguCanh &);

template <int N>
__attribute__((noinline)) void HamNho(NguCanh &c) {
    uint32_t a = c.r[N & 7], b = c.r[(N * 3 + 1) & 7];
    a = a * (2 * N + 1) + (b >> (N & 15));
    if (a & (1u << (N % 7))) b ^= a;
    c.r[N & 7] = a;
    c.r[(N * 3 + 1) & 7] = b;
}
template <int... I>
struct Day {};
template <int N, int... I>
struct TaoDay : TaoDay<N - 1, N - 1, I...> {};
template <int... I>
struct TaoDay<0, I...> {
    typedef Day<I...> kieu;
};
template <int... I>
void DoBang(Ham *b, Day<I...>) {
    Ham t[] = {HamNho<I>...};
    std::copy(t, t + sizeof...(I), b);
}

volatile uint64_t g_hut;  // giữ kết quả để trình biên dịch không bỏ vòng lặp

double DoNguyen(uint32_t n) {
    static uint8_t bang[65536];
    uint32_t x = 1;
    for (auto &v : bang) {
        x = x * 1664525 + 1013904223;
        v = uint8_t(x >> 24);
    }
    uint32_t h = 7, k = 0;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i++) {
        uint8_t v = bang[(h ^ i) & 65535];
        if (v < 85) h = h * 31 + v;
        else if (v < 170) h ^= (h >> 3) + v, k++;
        else h = (h << 5) - h - v;
    }
    double d = double(dn_ns() - t);
    g_hut = h + k;
    return d / n;
}

double DoGoi(uint32_t n) {
    Ham b[64];
    DoBang(b, TaoDay<64>::kieu());
    NguCanh c = {};
    for (int i = 0; i < 16; i++) c.r[i] = uint32_t(i * 77 + 1);
    uint32_t x = 5;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i++) {
        x = x * 1664525 + 1013904223;
        b[x >> 26](c);
    }
    double d = double(dn_ns() - t);
    g_hut = c.r[3];
    return d / n;
}

double DoDouble(uint32_t n) {
    volatile double v0 = 1.0000001, v1 = 0.9999997, v2 = 1e-7;
    double a = v0, b = v1, c = v2, s = 1.5;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i += 4) {
        // Mỗi phép kèm một lần kiểm khoảng số mũ, như đường nhanh của bộ dịch.
        s = s * a;
        if (__builtin_expect(!(__builtin_fabs(s) < 1e150), 0)) s = 1.5;
        s = s + c;
        if (__builtin_expect(!(__builtin_fabs(s) < 1e150), 0)) s = 1.5;
        s = s * b;
        if (__builtin_expect(!(__builtin_fabs(s) < 1e150), 0)) s = 1.5;
        s = s - c;
        if (__builtin_expect(!(__builtin_fabs(s) < 1e150), 0)) s = 1.5;
    }
    double d = double(dn_ns() - t);
    g_hut = uint64_t(s * 1e6);
    return d / n;
}

// Phép x87 lấy thẳng từ x86recomp (x86recomp/x87.h, MIT), cùng chuỗi nhân, cộng, nhân, trừ như trên.
// Direct3D 9 đặt FPU ở 24 bit, nên luồng chính của game chạy kiểu thứ nhất.
double DoX87So24(uint32_t n) {
    namespace X = recomp::x87;
    volatile float v0 = 1.0000001f, v1 = 0.9999999f, v2 = 1e-7f, v3 = 1.5f;
    auto nap = [](float f) { return X::run::FromOrdinaryF32(std::bit_cast<uint32_t>(f)); };
    X::run::V a = nap(v0), b = nap(v1), c = nap(v2), s = nap(v3);
    uint64_t co = 0;
    bool hong = false;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i += 4) {
        X::run::RV r;
        hong |= !X::run::Fast24Op(0, X::Op::Mul, s, a, &r); s = X::run::Val(r); co |= r.meta;
        hong |= !X::run::Fast24Op(0, X::Op::Add, s, c, &r); s = X::run::Val(r); co |= r.meta;
        hong |= !X::run::Fast24Op(0, X::Op::Mul, s, b, &r); s = X::run::Val(r); co |= r.meta;
        hong |= !X::run::Fast24Op(0, X::Op::Sub, s, c, &r); s = X::run::Val(r); co |= r.meta;
    }
    double d = double(dn_ns() - t);
    g_hut = s.sig + co;
    return hong ? -1 : d / n;
}

double DoX87Double(uint32_t n) {
    namespace X = recomp::x87;
    volatile double v0 = 1.0000001, v1 = 0.9999997, v2 = 1e-7, v3 = 1.5;
    double a = v0, b = v1, c = v2, s = v3;
    uint32_t co = 0;
    bool len = false, hong = false;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i += 4) {
        hong |= !X::run::ArithD(X::Op::Mul, s, a, &s, &co, &len);
        hong |= !X::run::ArithD(X::Op::Add, s, c, &s, &co, &len);
        hong |= !X::run::ArithD(X::Op::Mul, s, b, &s, &co, &len);
        hong |= !X::run::ArithD(X::Op::Sub, s, c, &s, &co, &len);
    }
    double d = double(dn_ns() - t);
    g_hut = uint64_t(s * 1e6) + co + len;
    return hong ? -1 : d / n;
}

// Phương án cho 24 bit: tính bằng float của CPU (làm tròn đúng một lần xuống 24 bit) và lấy phần dư để
// biết cờ "không chính xác", như ArithD làm với double. Chỉ để đo xem có đáng viết không.
inline bool ArithF(bool nhan, float a, float b, float *ra, uint32_t *co, bool *len) {
    float r, e;
    if (nhan) {
        r = a * b;
        e = std::fma(a, b, -r);
    } else {
        r = a + b;
        float bv = r - a;
        e = (a - (r - bv)) + (b - bv);
    }
    uint32_t k = std::bit_cast<uint32_t>(r), eb = std::bit_cast<uint32_t>(e);
    if (((k >> 23) & 0xFF) - 64 >= 128 && (k << 1)) return false;
    bool du = (eb << 1) != 0;
    *co |= du ? 0x20u : 0u;
    *len = du && ((eb ^ k) >> 31);
    *ra = r;
    return true;
}
double DoX87Float(uint32_t n) {
    volatile float v0 = 1.0000001f, v1 = 0.9999999f, v2 = 1e-7f, v3 = 1.5f;
    float a = v0, b = v1, c = v2, s = v3;
    uint32_t co = 0;
    bool len = false, hong = false;
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i += 4) {
        hong |= !ArithF(true, s, a, &s, &co, &len);
        hong |= !ArithF(false, s, c, &s, &co, &len);
        hong |= !ArithF(true, s, b, &s, &co, &len);
        hong |= !ArithF(false, s, -c, &s, &co, &len);
    }
    double d = double(dn_ns() - t);
    g_hut = uint64_t(double(s) * 1e6) + co + len;
    return hong ? -1 : d / n;
}

double DoVector(uint32_t n) {
    static float vao[4096][4], ra[4096][4];
    float m[4][4];
    for (int i = 0; i < 4; i++)
        for (int j = 0; j < 4; j++) m[i][j] = float(i * 4 + j + 1) * 0.01f;
    for (auto &v : vao)
        for (float &f : v) f = 1.25f;
    uint64_t t = dn_ns();
    for (uint32_t k = 0; k < n; k += 4096) {
#if defined(__aarch64__)
        float32x4_t c0 = vld1q_f32(m[0]), c1 = vld1q_f32(m[1]), c2 = vld1q_f32(m[2]), c3 = vld1q_f32(m[3]);
        for (int i = 0; i < 4096; i++) {
            float32x4_t v = vld1q_f32(vao[i]);
            float32x4_t r = vmulq_laneq_f32(c0, v, 0);
            r = vfmaq_laneq_f32(r, c1, v, 1);
            r = vfmaq_laneq_f32(r, c2, v, 2);
            r = vfmaq_laneq_f32(r, c3, v, 3);
            vst1q_f32(ra[i], r);
        }
#else
        for (int i = 0; i < 4096; i++)
            for (int j = 0; j < 4; j++)
                ra[i][j] = m[0][j] * vao[i][0] + m[1][j] * vao[i][1] + m[2][j] * vao[i][2] + m[3][j] * vao[i][3];
#endif
        vao[k / 4096 % 4096][0] = ra[7][1];
    }
    double d = double(dn_ns() - t);
    g_hut = uint64_t(ra[9][2]);
    return d / n;
}

double DoDuoi(uint32_t n) {
    constexpr uint32_t kO = (32u << 20) / 64;  // mỗi dòng cache một ô
    std::vector<uint32_t> v(size_t(kO) * 16);
    // Một chu trình qua mọi ô (Sattolo).
    std::vector<uint32_t> p(kO);
    for (uint32_t i = 0; i < kO; i++) p[i] = i;
    uint64_t x = 88172645463325252ull;
    for (uint32_t i = kO - 1; i > 0; i--) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        std::swap(p[i], p[uint32_t(x % i)]);
    }
    for (uint32_t i = 0; i < kO; i++) v[size_t(p[i]) * 16] = p[(i + 1) % kO];
    uint32_t o = p[0];
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < n; i++) o = v[size_t(o) * 16];
    double d = double(dn_ns() - t);
    g_hut = o;
    return d / n;
}

double DoChep(uint32_t lan) {
    constexpr size_t kN = 32u << 20;
    std::vector<uint8_t> a(kN, 1), b(kN, 2);
    uint64_t t = dn_ns();
    for (uint32_t i = 0; i < lan; i++) {
        memcpy(b.data(), a.data(), kN);
        a[i] = b[kN - 1 - i];
    }
    double d = double(dn_ns() - t);
    g_hut = b[5];
    return d / lan / double(kN / 1024);
}

}  // namespace

void dn_cpu(double ns[DN_SO_PHEP_CPU], GhiDong ghi) {
    for (int i = 0; i < DN_SO_PHEP_CPU; i++) ns[i] = 1e9;
    // Vòng đầu làm nóng nhân lớn; lấy lần nhanh nhất.
    for (int lan = 0; lan < 4; lan++) {
        double v[DN_SO_PHEP_CPU] = {DoNguyen(20000000), DoGoi(20000000),  DoDouble(40000000),
                                    DoVector(40960000), DoDuoi(3000000), DoChep(12),
                                    DoX87So24(20000000), DoX87Double(20000000), DoX87Float(20000000)};
        for (int i = 0; i < DN_SO_PHEP_CPU; i++) ns[i] = std::min(ns[i], v[i]);
    }
    for (int i = 0; i < DN_SO_PHEP_CPU; i++) in(ghi, "%s: %.3f ns", dn_ten_cpu[i], ns[i]);
}
