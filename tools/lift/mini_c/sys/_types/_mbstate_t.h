// Khai báo C tối giản, xem string.h ở thư mục trên. Cỡ và căn chỉnh như kiểu của Darwin.
#ifndef MINI_C_MBSTATE_T_H
#define MINI_C_MBSTATE_T_H
typedef union { char byte[128]; long long can; } mbstate_t;
#endif
