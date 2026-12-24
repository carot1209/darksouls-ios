// Cài đặt của người dùng thành biến môi trường mà runtime đọc.
#pragma once
#include <functional>
#include <string>

// `doc` trả về giá trị đã lưu của một khoá, hoặc -1 nếu chưa có. Phải gọi trước khi runtime chạy:
// runtime đọc phần lớn biến một lần. Trả về một dòng ghi giá trị đang dùng thật, để đưa vào nhật ký.
std::string ApCaiDat(const std::function<int(const char*)>& doc);
