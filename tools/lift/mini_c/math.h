// Khai báo C tối giản, xem string.h bên cạnh. Trên iOS arm64, long double chính là double.
#ifndef MINI_C_MATH_H
#define MINI_C_MATH_H
typedef float float_t;
typedef double double_t;
#define HUGE_VAL __builtin_huge_val()
#define HUGE_VALF __builtin_huge_valf()
#define HUGE_VALL __builtin_huge_vall()
#define INFINITY __builtin_inff()
#define NAN __builtin_nanf("")
#define FP_NAN 1
#define FP_INFINITE 2
#define FP_ZERO 3
#define FP_NORMAL 4
#define FP_SUBNORMAL 5
#ifdef __cplusplus
extern "C" {
#endif
#define MINI_1(ten) double ten(double); float ten##f(float); long double ten##l(long double);
#define MINI_2(ten) double ten(double, double); float ten##f(float, float); long double ten##l(long double, long double);
MINI_1(fabs) MINI_1(sqrt) MINI_1(floor) MINI_1(ceil) MINI_1(trunc) MINI_1(round) MINI_1(rint) MINI_1(nearbyint)
MINI_1(sin) MINI_1(cos) MINI_1(tan) MINI_1(asin) MINI_1(acos) MINI_1(atan) MINI_1(sinh) MINI_1(cosh) MINI_1(tanh)
MINI_1(exp) MINI_1(exp2) MINI_1(expm1) MINI_1(log) MINI_1(log2) MINI_1(log10) MINI_1(log1p) MINI_1(cbrt) MINI_1(logb)
MINI_2(atan2) MINI_2(pow) MINI_2(fmod) MINI_2(remainder) MINI_2(copysign) MINI_2(fmin) MINI_2(fmax) MINI_2(fdim)
MINI_2(hypot) MINI_2(nextafter)
double ldexp(double, int); float ldexpf(float, int); long double ldexpl(long double, int);
double frexp(double, int *); float frexpf(float, int *); long double frexpl(long double, int *);
double modf(double, double *); float modff(float, float *); long double modfl(long double, long double *);
double scalbn(double, int); float scalbnf(float, int); long double scalbnl(long double, int);
double fma(double, double, double); float fmaf(float, float, float); long double fmal(long double, long double, long double);
long lrint(double); long lrintf(float); long lrintl(long double);
long long llrint(double); long long llrintf(float); long long llrintl(long double);
#undef MINI_1
#undef MINI_2
#ifdef __cplusplus
}
#endif
#endif
