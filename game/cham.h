// Nút trên màn hình: trạng thái nút, cần trái và phần vuốt để xoay camera. Không dính tới UIKit nên thử được trên PC.
// Lớp vẽ và nhận chạm (ios/vo/tay_cam_ao.mm) gọi các hàm này từ luồng chính của app; game đọc qua XInput và DirectInput.
#pragma once

namespace cham {

enum Nut { A, B, X, Y, LB, RB, LT, RT, L3, R3, LEN, XUONG, TRAI, PHAI, START, BACK, SO_NUT };

void Bat(void (*rung)(float trai, float phai));  // cắm tay cầm ảo vào game; rung: game đòi rung, 0..1
bool DangDung();                                 // không có tay cầm thật, game đang đọc nút trên màn hình

// Cho nhật ký: tổng số lần bấm nút, số lần game hỏi, số bước game đã tính.
void Dem(int* nhan, int* doc, int* buoc);
// Góc camera theo sau nhân vật, radian; false khi không ở trong màn. Chỉ để thử.
bool GocCamera(float* ngang, float* doc);

void Nhan(Nut n, bool xuong);
void CanTrai(float x, float y);  // -1..1, lên là dương
void NhaHet();

// Ngón tay đang vuốt, toạ độ tính bằng điểm màn hình. `ngon` là con số bất kỳ khác nhau giữa các ngón.
// giu_quay: ngón này vuốt xa rồi giữ yên thì camera quay tiếp (nếu g_giu_de_quay đang bật).
void VuotXuong(const void* ngon, float x, float y, bool giu_quay = true);
void VuotDi(const void* ngon, float x, float y);
void VuotNha(const void* ngon);

extern float g_toc_xoay;     // người dùng chỉnh, 1 là mặc định
extern bool g_giu_de_quay;   // vuốt rồi giữ yên ngón tay thì camera quay tiếp

}  // namespace cham
