// Nút trên màn hình, phần vẽ và nhận chạm. Phần logic ở game/cham.cpp.
#pragma once

// Gọi một lần, trước khi chạy game. ban_phim: mở hay đóng bàn phím của iPhone (để gõ tên nhân vật).
void BatTayCamAo(void (*ban_phim)());
// Mức rung game đòi, 0..1. Gọi được từ mọi luồng.
void RungTayCamAo(float trai, float phai);
