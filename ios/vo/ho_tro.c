// Hai hàm trợ giúp mà clang của Apple tự gắn vào. Bản cuối ghép trên PC, nơi không có thư viện đó.
#include <stdbool.h>
#include <stdint.h>

typedef struct { uint32_t nen_tang, phien_ban; } PhienBan;
extern bool _availability_version_check(uint32_t so, PhienBan ds[]);

int32_t __isPlatformVersionAtLeast(uint32_t nen_tang, uint32_t lon, uint32_t nho, uint32_t va) {
  PhienBan v = {nen_tang, ((lon & 0xffff) << 16) | ((nho & 0xff) << 8) | (va & 0xff)};
  return _availability_version_check(1, &v);
}

// Chia 128 bit từng bit một. Runtime chỉ dùng nó ở phép chia hiếm gặp.
__uint128_t __udivti3(__uint128_t a, __uint128_t b) {
  __uint128_t q = 0, r = 0;
  for (int i = 127; i >= 0; i--) {
    r = (r << 1) | ((a >> i) & 1);
    if (r >= b) { r -= b; q |= (__uint128_t)1 << i; }
  }
  return q;
}
