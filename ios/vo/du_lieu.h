// Tìm dữ liệu game: trong app (IPA kèm dữ liệu, ghep_ipa.sh với KEM_DU_LIEU=1), không có thì trong Documents.
#pragma once
#import <Foundation/Foundation.h>

// Thư mục chứa DARKSOULS.exe: `goc`, hoặc sâu thêm tối đa `sau` tầng. Không có: nil.
NSString* TimGame(NSString* goc, int sau);

// Các file trong thư mục `cu` trùng tên và trùng cỡ với file của `moi` (đường dẫn tương đối). Save không bao giờ có ở đây.
NSArray<NSString*>* FileThua(NSString* cu, NSString* moi, unsigned long long* byte);

// Xoá đúng các file đó. Trả về số file xoá được.
int XoaFile(NSString* cu, NSArray<NSString*>* ds);
