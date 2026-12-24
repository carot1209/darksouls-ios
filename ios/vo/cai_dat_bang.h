// Sinh bởi tools/ios/tao_cai_dat.py, đừng sửa tay.
#pragma once
struct MucCaiDat { const char* khoa; int mac_dinh; const char* bien[8]; };
inline constexpr MucCaiDat kCaiDat[] = {
    {"khu_rang_cua", 0, {"", "RECOMP_UPSCALER=smaa"}},
    {"loc_nghieng", 0, {"", "DARKSOULS_ANISO=4", "DARKSOULS_ANISO=8", "DARKSOULS_ANISO=16"}},
    {"net_texture", 0, {"", "RECOMP_TEXTURE_SKIP=1", "RECOMP_ASTC=0"}},
    {"khong_cho_gpu", 1, {"DARKSOULS_ASYNC_READBACK=0", ""}},
    {"khung_cho", 1, {"", "RECOMP_FRAMES_IN_FLIGHT=2", "RECOMP_FRAMES_IN_FLIGHT=3"}},
    {"nhip", 1, {"DARKSOULS_NHIP=0", "", "DARKSOULS_NHIP=2"}},
    {"ghi_do", 1, {"", "DARKSOULS_FPS_REPORT=10"}},
    {"ghi_khung", 1, {"", "DARKSOULS_HITCH=50"}},
    {"do_cpu", 1, {"", "DARKSOULS_CPU_PROFILE=10 DARKSOULS_PERF=1"}},
    {"gpu_tung_luot", 0, {"", "RECOMP_GPU_PASSES=1"}},
};
