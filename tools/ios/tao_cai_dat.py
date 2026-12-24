"""Một bảng cài đặt, hai đầu ra: Settings.bundle/Root.plist (app Cài đặt) và cai_dat_bang.h (app đọc).

Chỉ đưa vào bảng mục đã có tác dụng thật. Mỗi lựa chọn là danh sách biến môi trường cho runtime.
Chạy lại sau khi sửa BANG:  python tools/ios/tao_cai_dat.py
"""
import pathlib
import plistlib

GOC = pathlib.Path(__file__).resolve().parents[2] / "ios" / "vo"

# (nhóm, chú thích, [(khoá, tên, mặc định, [(tên lựa chọn, "BIEN=giá trị ..."), ...])])
# Mặc định là số thứ tự lựa chọn. Lựa chọn "Tắt"/"Bật" thành công tắc.
BANG = [
    ("Đồ hoạ", "Các mục này có tác dụng sau khi mở lại game.", [
        ("khu_rang_cua", "Khử răng cưa (SMAA)", 0, [("Tắt", ""), ("Bật", "RECOMP_UPSCALER=smaa")]),
        ("loc_nghieng", "Lọc texture nghiêng", 0, [
            ("Theo game", ""), ("4x", "DARKSOULS_ANISO=4"), ("8x", "DARKSOULS_ANISO=8"),
            ("16x", "DARKSOULS_ANISO=16")]),
        ("net_texture", "Độ nét texture", 0, [
            ("Nét gốc", ""), ("Nhẹ RAM (bỏ lớp to nhất)", "RECOMP_TEXTURE_SKIP=1"),
            ("Không nén (tốn RAM, để so hình)", "RECOMP_ASTC=0")]),
        # Mục này mới có từ bản 0.7: tắt đi là như bản 0.6, mỗi khung hình CPU đứng chờ GPU vẽ xong.
        ("khong_cho_gpu", "Không đứng chờ GPU", 1, [("Tắt", "DARKSOULS_ASYNC_READBACK=0"), ("Bật", "")]),
        ("khung_cho", "Số khung hình gối đầu", 1, [
            ("4", ""), ("2 (bớt trễ)", "RECOMP_FRAMES_IN_FLIGHT=2"), ("3", "RECOMP_FRAMES_IN_FLIGHT=3")]),
    ]),
    ("Nhịp khung hình", "Khi máy không vẽ kịp 30 khung/giây. Có tác dụng sau khi mở lại game.", [
        # Cách 1 mới có từ bản 0.8, xem game/nhip_khung.cpp.
        ("nhip", "Khi vẽ không kịp", 1, [
            ("Như bản gốc (rơi xuống 15 FPS)", "DARKSOULS_NHIP=0"), ("Giữ tốc độ, bớt mất khung", ""),
            ("Không bỏ khung, game chậm lại", "DARKSOULS_NHIP=2")]),
    ]),
    ("Đo chỗ nghẽn", "Ghi vào ds_log.txt trong thư mục của app. Có tác dụng sau khi mở lại game.", [
        ("ghi_do", "Ghi FPS, GPU, RAM mỗi 10 giây", 1, [("Tắt", ""), ("Bật", "DARKSOULS_FPS_REPORT=10")]),
        ("ghi_khung", "Ghi từng khung hình chậm", 1, [("Tắt", ""), ("Bật", "DARKSOULS_HITCH=50")]),
        ("do_cpu", "Đo CPU từng luồng và từng hàm", 1, [
            ("Tắt", ""), ("Bật", "DARKSOULS_CPU_PROFILE=10 DARKSOULS_PERF=1")]),
        ("gpu_tung_luot", "Đo GPU từng lượt vẽ (tốn máy)", 0, [("Tắt", ""), ("Bật", "RECOMP_GPU_PASSES=1")]),
    ]),
]


def main():
    muc, dong = [], []
    for nhom, chu, ds in BANG:
        muc.append({"Type": "PSGroupSpecifier", "Title": nhom, "FooterText": chu})
        for khoa, ten, mac, lua in ds:
            assert 0 <= mac < len(lua), khoa
            cong_tac = [t for t, _ in lua] == ["Tắt", "Bật"]
            m = {"Type": "PSToggleSwitchSpecifier" if cong_tac else "PSMultiValueSpecifier",
                 "Key": khoa, "Title": ten, "DefaultValue": bool(mac) if cong_tac else mac}
            if not cong_tac:
                m |= {"Values": list(range(len(lua))), "Titles": [t for t, _ in lua]}
            muc.append(m)
            o = ", ".join('"%s"' % b for _, b in lua)
            dong.append('    {"%s", %d, {%s}},' % (khoa, mac, o))
    goi = GOC / "Settings.bundle"
    goi.mkdir(parents=True, exist_ok=True)
    (goi / "Root.plist").write_bytes(plistlib.dumps({"PreferenceSpecifiers": muc, "StringsTable": "Root"}))
    (GOC / "cai_dat_bang.h").write_text(
        "// Sinh bởi tools/ios/tao_cai_dat.py, đừng sửa tay.\n#pragma once\n"
        "struct MucCaiDat { const char* khoa; int mac_dinh; const char* bien[8]; };\n"
        "inline constexpr MucCaiDat kCaiDat[] = {\n" + "\n".join(dong) + "\n};\n",
        encoding="utf-8", newline="\n")
    print(len(dong), "mục")


main()
