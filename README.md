# Dark Souls: Prepare to Die Edition trên iPhone (bản dịch tĩnh)

Công cụ để tự chuyển bản PC (Steam) mà bạn có thành app iPhone. Kho này **không chứa gì của game**: không file game, không mã dịch từ exe, không shader. Mọi thứ đó được tạo trên máy của người có game, và không được chia sẻ.

Nền: [x86recomp](https://github.com/aplaino/x86recomp) (MIT), dịch mã x86 32-bit thành C++, kèm Win32 và Direct3D 9 viết lại bằng Metal.

## Thư mục
| Thư mục | Nội dung |
|---|---|
| `tools/setup` | Cài gói và dựng công cụ trong WSL (Ubuntu 26.04) |
| `tools/dsgoi.py` | Đọc gói dữ liệu của game (bhd5/bdt, DCX, BND3, BHF3, TPF) |
| `tools/shader` | Lấy shader, dịch bytecode SM3 sang Metal, gói cho app dò máy |
| `tools/lift` | Dò hàm, lọc hàm giả, đọc bảng nhảy, dịch mã, biên dịch cho iPhone ngay trên PC |
| `tools/ios` | Ghép IPA trên PC (`ghep_ipa.sh`), kèm dữ liệu game của bạn vào IPA (`kem_du_lieu.py`), gọi máy Mac của GitHub |
| `patches/x86recomp` | Bản vá cho x86recomp `33581ac`. Bản 0007 (DXT sang ASTC) dựa trên [DiOShonored](https://github.com/OMetaVR/DiOShonored) (MIT, `LICENSE.DiOShonored`). Bản 0010, 0011: tính số thực x87 bằng double của máy, gọi hàm nhỏ không qua ngăn xếp |
| `tools/texture` | Thử bộ chuyển ASTC trên texture lấy từ bản game của bạn |
| `manifest` | Địa chỉ đặc biệt của exe bản Steam |
| `game` | Phần khởi động của game trên nền x86recomp, dựa trên darksouls-mac (MIT). `noi_tuyen.h`: vài hàm nhỏ nóng viết lại; `nhip_khung.cpp`: nhịp khung hình khi máy vẽ không kịp. Dựng được cho Linux để thử logic |
| `ios/vo` | Vỏ app: nhật ký, cài đặt, tay cầm trên màn hình (`tay_cam_ao.mm`, hình nút ở `hinh_nut.h`; logic ở `game/cham.cpp`) |
| `ios/thu_nut` | Thử tay cầm trên màn hình trong máy giả lập, không cần game (GitHub Actions `thu-nut`) |
| `ios/do_may` | App dò máy: đo bộ nhớ, bắt lỗi, GPU, CPU, và biên dịch shader thật trên iPhone. `x87.h` lấy từ x86recomp (MIT) |

## Thứ tự chạy (trong WSL, trừ chỗ ghi Windows)
1. `tools/setup/wsl_goi.sh`, rồi `tools/setup/wsl_dung_cong_cu.sh`
2. Shader: `tools/shader/trich_shader.py` (Windows) → `dich_msl` → `tools/shader/dong_goi_shader.py`
3. Mã: `tools/lift/bang_nhay.py` (một lần), rồi `tools/lift/chay_het.sh` (dò hàm, lọc hàm giả, dịch mã)
   - Bản chạy thử trên PC: `tools/setup/wsl_dung_game.sh game` → `tools/setup/wsl_chay_thu.sh <số giây>`
   - Bản cho iPhone: `tools/lift/bien_dich.sh`
4. App dò máy: GitHub Actions `do-may` dựng IPA → `tools/ios/chen_file.py` chèn `shaders.bin` trên PC
