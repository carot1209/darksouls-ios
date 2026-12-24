// Các phép đo không cần Metal: chạy được cả trên iPhone, macOS và Linux.
#ifndef DO_NEN_H
#define DO_NEN_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef void (*GhiDong)(const char *dong);  // nhận một dòng kết quả, không có ký tự xuống dòng

uint64_t dn_ns(void);  // đồng hồ, nano giây

// 1. Không gian địa chỉ: đặt chỗ 4 GB như runtime của game cần, và còn thừa bao nhiêu sau đó.
typedef struct {
    double lon_nhat_gb;    // vùng PROT_NONE liền một khối lớn nhất đặt được
    int duoc_4gb;          // đặt được đúng 4 GiB
    double con_lai_gb;     // tổng đặt thêm được (từng khối 256 MB) khi vẫn giữ 4 GiB
    double trang_kb;       // cỡ trang
} KetQuaDiaChi;
KetQuaDiaChi dn_dia_chi(GhiDong ghi);

// 2. Bắt lỗi truy cập bộ nhớ như runtime làm: mở trang ngay trong bộ xử lý tín hiệu, và biến lỗi thành
// ngoại lệ C++ mà hàm gọi bắt được. Trả về bit 0 = mở trang được, bit 1 = ném ngoại lệ được.
int dn_bat_loi(GhiDong ghi);

// 3. CPU: thời gian mỗi phép của vài kiểu việc giống mã đã dịch. Cùng mã này chạy trên máy Mac của
// GitHub để có tỉ lệ A13 / M1.
#define DN_SO_PHEP_CPU 9
extern const char *const dn_ten_cpu[DN_SO_PHEP_CPU];
void dn_cpu(double ns_moi_phep[DN_SO_PHEP_CPU], GhiDong ghi);

#ifdef __cplusplus
}
#endif
#endif
