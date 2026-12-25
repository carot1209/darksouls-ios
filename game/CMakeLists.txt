# Dựng game trên PC (Linux/WSL) để chạy thử exe trước khi lên iPhone. Xem tools/setup/wsl_dung_game.sh.
cmake_minimum_required(VERSION 3.25)
project(darksouls LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_LINK_DEPENDS_NO_SHARED ON)
set(X86RECOMP_DIR "" CACHE PATH "Mã nguồn x86recomp đã áp bản vá")
set(MA_DA_DICH "" CACHE PATH "Thư mục mã C++ do recomp_lift sinh ra")
set(RECOMP_SSE_HOST ON CACHE BOOL "Số thực SSE tính thẳng bằng CPU")
add_subdirectory("${X86RECOMP_DIR}" x86recomp EXCLUDE_FROM_ALL)

recomp_add_lifted(ds_ma "${MA_DA_DICH}")
# Bản PC chỉ để thử logic: -O1 biên dịch nhanh hơn -O2 mặc định của recomp_add_lifted.
set(MUC_TOI_UU "-O1" CACHE STRING "Mức tối ưu cho mã đã dịch")
target_compile_options(ds_ma PRIVATE ${MUC_TOI_UU})
target_include_directories(ds_ma PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}") # noi_tuyen.h
add_executable(darksouls main.cpp chay_game.cpp nhip_khung.cpp cham.cpp thu_noi_tuyen.cpp thu_cham.cpp $<TARGET_OBJECTS:ds_ma>)
# Các module HLE tự đăng ký khi nạp, không có ký hiệu nào được gọi thẳng: phải giữ chúng khi liên kết.
target_compile_definitions(darksouls PRIVATE DS_THU) # các phép thử chỉ có ở bản PC
target_link_options(darksouls PRIVATE "LINKER:--no-as-needed")
target_link_libraries(darksouls PRIVATE recomp_runtime recomp_d3d9 recomp_dinput8 recomp_xinput recomp_online
                      recomp_dsound recomp_quartz)
set_target_properties(darksouls PROPERTIES ENABLE_EXPORTS ON)
