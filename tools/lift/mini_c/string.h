// Khai báo C tối giản để biên dịch mã đã dịch cho iOS mà không cần SDK (xem bien_dich.env). Hàm thật nằm trong
// libSystem của iPhone; chữ ký theo chuẩn C.
#ifndef MINI_C_STRING_H
#define MINI_C_STRING_H
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
void *memcpy(void *__restrict, const void *__restrict, size_t);
void *memmove(void *, const void *, size_t);
void *memset(void *, int, size_t);
int memcmp(const void *, const void *, size_t);
void *memchr(const void *, int, size_t);
size_t strlen(const char *);
int strcmp(const char *, const char *);
int strncmp(const char *, const char *, size_t);
char *strchr(const char *, int);
char *strrchr(const char *, int);
char *strpbrk(const char *, const char *);
char *strstr(const char *, const char *);
#ifdef __cplusplus
}
#endif
#endif
