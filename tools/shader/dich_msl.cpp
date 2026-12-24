// dich_msl: dịch shader Direct3D 9 đã biên dịch (.vso/.pso) sang mã nguồn Metal, trên Linux.
//
//   dich_msl <thư mục .vso/.pso> <thư mục ra> [--nen-tang ios|macos]
//
// Đi đúng con đường mà bộ dựng hình Metal của x86recomp đi lúc chạy
// (src/runtime/gfx/metal_device.mm, CreateShader): bytecode -> GLSL
// (hlsl::TranslateBytecode) + phần mở đầu cho Metal (metal_prelude.h) ->
// SPIR-V (glslang) -> MSL (SPIRV-Cross) -> macro R_ALPHA_TEST. Khác một chỗ:
// mặc định báo cho SPIRV-Cross nền tảng là iOS.
//
// Ghi <hash>.metal cho từng shader và bao_cao.tsv. Trả mã 1 nếu có shader lỗi.
// Mã nguồn sinh ra là nội dung dẫn xuất từ game: chỉ để trên máy bạn.

#include <spirv_cross/spirv_cross_c.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

#include "runtime/gfx/metal_prelude.h"
#include "runtime/gfx/shader_compile.h"
#include "runtime/hlsl/hlsl.h"

namespace fs = std::filesystem;
using namespace recomp;

namespace {

bool SpirvSangMsl(const std::vector<uint32_t>& spirv, bool ios, std::string* msl, std::string* loi) {
  spvc_context ctx = nullptr;
  if (spvc_context_create(&ctx) != SPVC_SUCCESS) {
    *loi = "spvc_context_create";
    return false;
  }
  auto thu = [&](spvc_result r) {
    if (r == SPVC_SUCCESS) return true;
    *loi = spvc_context_get_last_error_string(ctx);
    return false;
  };
  spvc_parsed_ir ir = nullptr;
  spvc_compiler c = nullptr;
  spvc_compiler_options o = nullptr;
  const char* ra = nullptr;
  bool ok =
      thu(spvc_context_parse_spirv(ctx, spirv.data(), spirv.size(), &ir)) &&
      thu(spvc_context_create_compiler(ctx, SPVC_BACKEND_MSL, ir, SPVC_CAPTURE_MODE_TAKE_OWNERSHIP, &c)) &&
      thu(spvc_compiler_create_compiler_options(c, &o)) &&
      thu(spvc_compiler_options_set_uint(o, SPVC_COMPILER_OPTION_MSL_VERSION, SPVC_MAKE_MSL_VERSION(2, 1, 0))) &&
      thu(spvc_compiler_options_set_uint(o, SPVC_COMPILER_OPTION_MSL_PLATFORM,
                                         ios ? SPVC_MSL_PLATFORM_IOS : SPVC_MSL_PLATFORM_MACOS)) &&
      thu(spvc_compiler_options_set_bool(o, SPVC_COMPILER_OPTION_MSL_ENABLE_DECORATION_BINDING, SPVC_TRUE)) &&
      thu(spvc_compiler_options_set_bool(o, SPVC_COMPILER_OPTION_MSL_ENABLE_CLIP_DISTANCE_USER_VARYING,
                                         SPVC_FALSE)) &&
      thu(spvc_compiler_install_compiler_options(c, o)) && thu(spvc_compiler_compile(c, &ra));
  if (ok) *msl = ra;
  spvc_context_destroy(ctx);
  return ok;
}

struct Dem {
  int tong = 0, loi = 0;
};

}  // namespace

int main(int argc, char** argv) {
  if (argc < 3) {
    std::fprintf(stderr, "dich_msl <thư mục .vso/.pso> <thư mục ra> [--nen-tang ios|macos]\n");
    return 2;
  }
  bool ios = true;
  for (int i = 3; i < argc; i++)
    if (!std::strcmp(argv[i], "--nen-tang") && i + 1 < argc) ios = std::strcmp(argv[++i], "macos") != 0;
  const fs::path vao = argv[1], ra = argv[2];
  fs::create_directories(ra);

  std::vector<fs::path> ds;
  for (const auto& e : fs::directory_iterator(vao)) {
    const std::string d = e.path().extension().string();
    if (d == ".vso" || d == ".pso") ds.push_back(e.path());
  }
  std::sort(ds.begin(), ds.end());

  std::ofstream bc(ra / "bao_cao.tsv", std::ios::binary);
  bc << "hash\tloai\tphien_ban\tvaryings\tmau_ra\tghi_do_sau\tsampler\tthanh_ghi_c\tdau_vao\tbyte_msl\tket_qua\n";
  Dem dem;
  for (const fs::path& p : ds) {
    dem.tong++;
    const bool vs = p.extension() == ".vso";
    std::ifstream f(p, std::ios::binary);
    std::vector<char> b((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    std::string loi, msl;
    hlsl::Program prog;
    auto dich = [&]() {
      if (b.size() < 8 || b.size() % 4) {
        loi = "kích thước không chia hết cho 4";
        return false;
      }
      std::vector<uint32_t> tep(b.size() / 4);
      std::memcpy(tep.data(), b.data(), b.size());
      // Đọc như lúc chạy: đi theo độ dài từng lệnh tới END.
      std::vector<uint32_t> t = hlsl::ReadBytecode([&](size_t i) { return tep[i]; }, tep.size());
      if (t.size() != tep.size()) {
        loi = t.empty() ? "không thấy END" : "END sớm hơn cuối file";
        return false;
      }
      if (!hlsl::TranslateBytecode(t.data(), t.size(), &prog, &loi)) return false;
      const std::string glsl = "#version 450\n" + gfx::MetalShaderPrelude(prog.stage) + prog.glsl;
      std::vector<uint32_t> spirv;
      if (!gfx::GlslToSpirv(glsl, vs ? gfx::ShaderStage::Vertex : gfx::ShaderStage::Fragment, &spirv, &loi)) {
        loi = "GLSL: " + loi;
        return false;
      }
      if (!SpirvSangMsl(spirv, ios, &msl, &loi)) {
        loi = "MSL: " + loi;
        return false;
      }
      if (!vs && !gfx::MetalLeanMacros(&msl, false) && (prog.color_outputs & 1)) {
        loi = "không thấy chỗ đặt R_ALPHA_TEST (phiên bản SPIRV-Cross khác)";
        return false;
      }
      return true;
    };
    const bool ok = dich();
    if (!ok) {
      dem.loi++;
      std::replace(loi.begin(), loi.end(), '\n', ' ');
      std::replace(loi.begin(), loi.end(), '\t', ' ');
      std::fprintf(stderr, "LỖI %s: %s\n", p.filename().c_str(), loi.c_str());
    } else {
      std::ofstream(ra / (p.stem().string() + ".metal"), std::ios::binary) << msl;
    }
    uint32_t smp = 0;
    for (const auto& s : prog.samplers) smp |= 1u << s.reg;
    char dong[256];
    std::snprintf(dong, sizeof dong, "\t%s\t%u_%u\t%08x\t%x\t%d\t%08x\t%u\t%zu\t%zu\t", vs ? "vs" : "ps", prog.major,
                  prog.minor, hlsl::VaryingMask(prog), prog.color_outputs, prog.writes_depth ? 1 : 0, smp,
                  prog.float_regs, prog.inputs.size(), msl.size());
    bc << p.stem().string() << dong << (ok ? "ok" : loi) << "\n";
  }
  std::printf("%d shader, %d dịch được, %d lỗi (nền tảng %s) -> %s\n", dem.tong, dem.tong - dem.loi, dem.loi,
              ios ? "iOS" : "macOS", ra.c_str());
  return dem.loi ? 1 : 0;
}
