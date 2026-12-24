#pragma once
// Vài hàm nhỏ mà game gọi hàng nghìn lần mỗi khung, viết lại bằng phép vectơ và nội tuyến ngay chỗ gọi
// (chỉ thị `inline` trong manifest). Chỗ gọi không phải cất và nạp lại thanh ghi như khi gọi hàm thật.
//
// Quy ước, để kết quả giống bản gốc từng bit:
// - Lúc vào, tham số thứ nhất ở [esp] (địa chỉ trở về không được đẩy vào ngăn xếp); lúc ra, esp đã cộng phần
//   mà hàm gốc tự dọn (ret N).
// - Chỉ ghi eax là giá trị trả về. Thanh ghi khác giữ nguyên: exe được tối ưu lúc liên kết nên nơi gọi có thể biết
//   hàm gốc không đụng thanh ghi nào.
// - Bản gốc tính bằng double rồi làm tròn về float. Cộng hai float như vậy, hay nhân hai float, cho đúng kết quả của
//   phép float (53 >= 2 * 24 + 2). Nhân rồi cộng thì không, nên phép đó vẫn làm bằng double.
// Tệp này chỉ dùng cho bản dịch của DARKSOULS.exe 1.0.0.0; địa chỉ là địa chỉ hàm trong exe đó.

#include <cstdint>
#include <cstring>

#define DS_THANH_GHI                                                                                     \
  uint8_t *const B, [[maybe_unused]] uint32_t &eax, [[maybe_unused]] uint32_t &ecx,                      \
      [[maybe_unused]] uint32_t &edx, [[maybe_unused]] uint32_t &ebx, [[maybe_unused]] uint32_t &esp,    \
      [[maybe_unused]] uint32_t &ebp, [[maybe_unused]] uint32_t &esi, [[maybe_unused]] uint32_t &edi
#define DS_NOI [[gnu::always_inline]] inline

namespace recomp::native {

using F4 = float __attribute__((vector_size(16)));
using D4 = double __attribute__((vector_size(32)));

template <class T>
DS_NOI T Doc(const uint8_t* B, uint32_t a) {
  T v;
  std::memcpy(&v, B + a, sizeof v);
  return v;
}
template <class T>
DS_NOI void Ghi(uint8_t* B, uint32_t a, T v) {
  std::memcpy(B + a, &v, sizeof v);
}
DS_NOI uint32_t Ts(const uint8_t* B, uint32_t esp, int i) { return Doc<uint32_t>(B, esp + 4 * i); }

// Hai vectơ 4 số có khác nhau không (NaN tính là khác).
DS_NOI bool Khac(F4 a, F4 b) {
  const auto bang = a == b;
  return !__builtin_reduce_and(bang);
}

// al = *eax != *ts0; ret 4
DS_NOI void i_00407F50(DS_THANH_GHI) {
  eax = Khac(Doc<F4>(B, eax), Doc<F4>(B, Ts(B, esp, 0)));
  esp += 4;
}
// *ts0 = *ts1 + *ts2; ret
DS_NOI void i_004078D0(DS_THANH_GHI) {
  const uint32_t ra = Ts(B, esp, 0);
  Ghi<F4>(B, ra, Doc<F4>(B, Ts(B, esp, 1)) + Doc<F4>(B, Ts(B, esp, 2)));
  eax = ra;
}
// Ba hàng của ma trận 3x4: ra = a + b.
DS_NOI void Cong3Hang(uint8_t* B, uint32_t ra, uint32_t a, uint32_t b) {
  for (int i = 0; i < 48; i += 16) Ghi<F4>(B, ra + i, Doc<F4>(B, a + i) + Doc<F4>(B, b + i));
}
// *esi = *ts0 + *eax; ret
DS_NOI void i_00421DE0(DS_THANH_GHI) {
  Cong3Hang(B, esi, Ts(B, esp, 0), eax);
  eax = esi;
}
// *ecx = *eax + *ts0; ret 4
DS_NOI void i_00421E70(DS_THANH_GHI) {
  Cong3Hang(B, ecx, eax, Ts(B, esp, 0));
  eax = ecx;
  esp += 4;
}
// *ts0 = *ts1 * *ts2 + *ts3; ret
DS_NOI void i_00553700(DS_THANH_GHI) {
  const uint32_t ra = Ts(B, esp, 0);
  const D4 a = __builtin_convertvector(Doc<F4>(B, Ts(B, esp, 1)), D4);
  const D4 b = __builtin_convertvector(Doc<F4>(B, Ts(B, esp, 2)), D4);
  const D4 c = __builtin_convertvector(Doc<F4>(B, Ts(B, esp, 3)), D4);
  Ghi<F4>(B, ra, __builtin_convertvector(a * b + c, F4));
  eax = ra;
}
// *ts0 = *ts1 * *ts2; ret
DS_NOI void i_005537E0(DS_THANH_GHI) {
  const uint32_t ra = Ts(B, esp, 0);
  Ghi<F4>(B, ra, Doc<F4>(B, Ts(B, esp, 1)) * Doc<F4>(B, Ts(B, esp, 2)));
  eax = ra;
}
// Bốn số của *ts0 = ts1; ret
DS_NOI void i_00403AC0(DS_THANH_GHI) {
  const uint32_t ra = Ts(B, esp, 0), v = Ts(B, esp, 1);
  for (int i = 0; i < 16; i += 4) Ghi<uint32_t>(B, ra + i, v);
  eax = ra;
}
// edx:eax <<= cl (hàm __allshl của trình biên dịch); ret
DS_NOI void i_00AC2390(DS_THANH_GHI) {
  const uint32_t n = ecx & 0xFF;
  const uint64_t v = n < 64 ? (uint64_t(edx) << 32 | eax) << n : 0;
  eax = uint32_t(v);
  edx = uint32_t(v >> 32);
}
// memcpy(ts0, ts1, ts2) của trình biên dịch, bản gốc cũng xử lý hai vùng chồng nhau; ret
DS_NOI void i_00AC0B20(DS_THANH_GHI) {
  const uint32_t ra = Ts(B, esp, 0);
  std::memmove(B + ra, B + Ts(B, esp, 1), Ts(B, esp, 2));
  eax = ra;
}
// Phép kiểm lỗi gỡ rối của Visual C++ mà exe để sót (/RTC1): _RTC_CheckEsp sau mỗi lần gọi hàm và
// _RTC_CheckStackVars cuối mỗi hàm. Chúng chỉ làm gì đó khi chương trình đã hỏng ngăn xếp.
DS_NOI void i_00AC6A75(DS_THANH_GHI) {}
DS_NOI void i_00AC6A98(DS_THANH_GHI) {}

}  // namespace recomp::native
