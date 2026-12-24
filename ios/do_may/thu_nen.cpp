// Chạy các phép đo của do_nen.cpp trên máy tính (Linux, macOS), để thử mã và lấy số của máy Mac làm mốc.
//   clang++ -std=c++20 -O2 $(cat co_nen.txt) do_nen.cpp thu_nen.cpp -o thu_nen && ./thu_nen
// co_nen.txt: cờ biên dịch của mã đã dịch trong x86recomp (recomp_add_lifted, RECOMP_FAULT_FRAME_FLAGS).
#include <stdio.h>

#include "do_nen.h"

static void ra(const char *s) { puts(s); fflush(stdout); }

int main() {
    KetQuaDiaChi k = dn_dia_chi(ra);
    int l = dn_bat_loi(ra);
    double ns[DN_SO_PHEP_CPU];
    dn_cpu(ns, ra);
    bool ok = k.duoc_4gb && l == 3;
    puts(ok ? "KẾT QUẢ: đủ điều kiện cho runtime" : "KẾT QUẢ: thiếu điều kiện");
    return ok ? 0 : 1;
}
