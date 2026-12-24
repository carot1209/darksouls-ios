// Thử bộ chuyển DXT sang ASTC trên texture thật của game: thu_astc <dxt.bin> <thư mục tạm> <astcenc>
// Đo tốc độ trên toàn bộ; lấy tối đa 256 khối mỗi texture, giải bằng astcenc của ARM rồi so với bản giải DXT của runtime.
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <vector>

#include "runtime/gfx/astc.h"

using namespace recomp::gfx;
struct Tex { int k, w, h; size_t dau, khoi; double se[2] = {0, 0}; int n = 0; int lon = 0; std::string ten = {}; };
static double Db(double se, double n) { return se > 0 ? 10 * std::log10(255.0 * 255.0 * n / se) : 99; }

int main(int c, char** v) {
  if (c < 4) return 2;
  FILE* f = fopen(v[1], "rb");
  std::vector<Tex> ds;
  std::vector<uint8_t> goc, astc;   // khối mẫu
  double tg_astc = 0, tg_rgba = 0, diem = 0;
  std::map<std::string, double> loai;
  uint32_t d[6];
  uint32_t rnd = 1;
  while (fread(d, 4, 6, f) == 6) {
    std::string ten(d[5], 0);
    std::vector<uint8_t> b(d[4]);
    if (fread(ten.data(), 1, d[5], f) != d[5] || fread(b.data(), 1, d[4], f) != d[4]) return 1;
    const Format fm = d[0] == 1 ? Format::DXT1 : d[0] == 3 ? Format::DXT3 : Format::DXT5;
    const uint32_t bs = d[0] == 1 ? 8 : 16, bw = (d[1] + 3) / 4, bh = (d[2] + 3) / 4, n = bw * bh;
    if (n * bs != d[4]) { printf("cỡ lạ: %s %ux%u\n", ten.c_str(), d[1], d[2]); continue; }
    std::vector<uint8_t> a(size_t(n) * 16);
    std::vector<uint32_t> px(size_t(d[1]) * d[2]);
    auto t0 = std::chrono::steady_clock::now();
    DxtToAstc(b.data(), bw * bs, fm, int(d[1]), int(d[2]), a.data());
    auto t1 = std::chrono::steady_clock::now();
    DecodeDxt(b.data(), bw * bs, fm, int(d[1]), int(d[2]), px.data());
    auto t2 = std::chrono::steady_clock::now();
    tg_astc += std::chrono::duration<double>(t1 - t0).count();
    tg_rgba += std::chrono::duration<double>(t2 - t1).count();
    diem += double(d[1]) * d[2];
    for (uint32_t i = 0; i < n; i++) {
      const uint8_t* s = &b[size_t(i) * bs] + (bs - 8);
      const uint32_t r0 = s[0] | s[1] << 8, r1 = s[2] | s[3] << 8, x = s[4] | s[5] << 8 | s[6] << 16 | uint32_t(s[7]) << 24;
      if (d[0] != 1) loai["dxt3/5"]++;
      else if (r0 > r1) loai["dxt1 bốn màu"]++;
      else if (r0 == r1) loai["dxt1 một màu"]++;
      else if (x & x >> 1 & 0x55555555u) loai["dxt1 ba màu, có điểm trong suốt"]++;
      else if (x & 0xAAAAAAAAu) loai["dxt1 ba màu, dùng màu giữa"]++;
      else loai["dxt1 ba màu, chỉ hai đầu"]++;
    }
    Tex t{int(d[0]), int(d[1]), int(d[2]), astc.size() / 16, std::min(n, 256u)};
    t.ten = ten;
    for (uint32_t i = 0; i < t.khoi; i++) {
      rnd = rnd * 1664525u + 1013904223u;
      const uint32_t k = n <= 256 ? i : uint32_t(uint64_t(rnd) * n >> 32);
      astc.insert(astc.end(), &a[size_t(k) * 16], &a[size_t(k) * 16] + 16);
      uint32_t o[16];
      DecodeDxt(&b[size_t(k) * bs], bs, fm, 4, 4, o);
      for (uint32_t p : o) for (int q : {16, 8, 0, 24}) goc.push_back(uint8_t(p >> q));
    }
    ds.push_back(t);
  }
  printf("%zu texture, %.0f triệu điểm; sang ASTC %.2f s (%.0f triệu điểm/s), bung RGBA %.2f s (%.0f triệu điểm/s)\n", ds.size(),
         diem / 1e6, tg_astc, diem / 1e6 / tg_astc, tg_rgba, diem / 1e6 / tg_rgba);
  double tong = 0;
  for (auto& [k, n] : loai) tong += n;
  for (auto& [k, n] : loai) printf("  %-36s %6.2f%%\n", k.c_str(), 100 * n / tong);
  // Xếp khối thành ảnh rộng 4096 cho astcenc, giải ra TGA (BGRA, nén RLE).
  const size_t tat = astc.size() / 16, moi = 1024 * 1024;
  std::vector<uint8_t> ra(tat * 64);
  for (size_t o = 0, so = 0; o < tat; o += moi, so++) {
    const uint32_t n = uint32_t(std::min(moi, tat - o)), H = (n + 1023) / 1024 * 4;
    std::string p = std::string(v[2]) + "/m" + std::to_string(so);
    FILE* g = fopen((p + ".astc").c_str(), "wb");
    const uint8_t h[16] = {0x13, 0xAB, 0xA1, 0x5C, 4, 4, 1, 0, 16, 0, uint8_t(H), uint8_t(H >> 8), 0, 1, 0, 0};
    fwrite(h, 1, 16, g);
    std::vector<uint8_t> kh(size_t(H) * 1024 / 4 * 16);
    memcpy(kh.data(), &astc[o * 16], size_t(n) * 16);
    for (size_t i = n; i < kh.size() / 16; i++) memcpy(&kh[i * 16], &astc[0], 16);
    fwrite(kh.data(), 1, kh.size(), g);
    fclose(g);
    if (system((std::string(v[3]) + " -dl " + p + ".astc " + p + ".tga -silent").c_str())) { puts("astcenc báo lỗi"); return 1; }
    g = fopen((p + ".tga").c_str(), "rb");
    uint8_t th[18];
    if (fread(th, 1, 18, g) != 18) return 1;
    std::vector<uint8_t> im(size_t(H) * 4096 * 4);
    fseek(g, 18 + th[0], SEEK_SET);
    if (th[2] != 10 || th[16] != 32) { printf("TGA lạ: %d %d\n", th[2], th[16]); return 1; }
    for (size_t i = 0; i < im.size();) {  // RLE
      const int k = fgetc(g);
      if (k < 0) return 1;
      const size_t m = size_t(k & 127) + 1;
      if (i + m * 4 > im.size() || fread(&im[i], 4, k & 128 ? 1 : m, g) != (k & 128 ? 1 : m)) return 1;
      if (k & 128) for (size_t j = 1; j < m; j++) memcpy(&im[i + j * 4], &im[i], 4);
      i += m * 4;
    }
    fclose(g);
    const bool tren = th[17] & 0x20;
    for (uint32_t i = 0; i < n; i++)
      for (int e = 0; e < 16; e++) {
        uint32_t y = i / 1024 * 4 + e / 4, x = i % 1024 * 4 + e % 4;
        if (!tren) y = H - 1 - y;
        const uint8_t* s = &im[(size_t(y) * 4096 + x) * 4];
        uint8_t* q = &ra[((o + i) * 16 + e) * 4];
        q[0] = s[2], q[1] = s[1], q[2] = s[0], q[3] = s[3];
      }
  }
  // Điểm trong suốt hẳn không tính màu; điểm đó ghi riêng.
  std::vector<double> mau, al;
  double sai_alpha = 0;
  size_t hong = 0;
  for (Tex& t : ds) {
    double n = 0;
    for (size_t i = t.dau * 16; i < (t.dau + t.khoi) * 16; i++) {
      const uint8_t *a = &goc[i * 4], *b = &ra[i * 4];
      if (b[0] == 255 && b[1] == 0 && b[2] == 255 && !(a[0] > 240 && a[1] < 15 && a[2] > 240)) hong++;  // màu báo lỗi của ASTC
      const int da = std::abs(a[3] - b[3]);
      t.se[1] += da * da;
      sai_alpha = std::max(sai_alpha, double(da));
      if (a[3] == 0) continue;
      n++;
      for (int c2 = 0; c2 < 3; c2++) { const int x = std::abs(a[c2] - b[c2]); t.se[0] += x * x; t.lon = std::max(t.lon, x); }
    }
    t.se[0] = n ? Db(t.se[0], n * 3) : 99;
    t.se[1] = Db(t.se[1], double(t.khoi) * 16);
    mau.push_back(t.se[0]);
    if (t.k != 1) al.push_back(t.se[1]);
  }
  auto in = [](const char* n, std::vector<double> x) {
    std::sort(x.begin(), x.end());
    printf("%s: kém nhất %.1f dB, 1%% kém nhất dưới %.1f, trung vị %.1f\n", n, x[0], x[x.size() / 100], x[x.size() / 2]);
  };
  in("màu", mau);
  in("độ trong của DXT3/5", al);
  printf("khối hỏng: %zu; độ trong sai nhiều nhất %.0f/255\n", hong, sai_alpha);
  for (int c2 = 0; c2 < 2; c2++) {
    std::sort(ds.begin(), ds.end(), [&](const Tex& a, const Tex& b) { return a.se[c2] < b.se[c2]; });
    printf("kém nhất về %s:\n", c2 ? "độ trong" : "màu");
    for (int i = 0; i < 12; i++) printf("  %5.1f dB  DXT%d %dx%d lệch tối đa %d  %s\n", ds[i].se[c2], ds[i].k, ds[i].w, ds[i].h, ds[i].lon, ds[i].ten.c_str());
  }
}
