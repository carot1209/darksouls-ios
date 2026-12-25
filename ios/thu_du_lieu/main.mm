// Thử ios/vo/du_lieu.mm trên macOS với file giả, không cần game.
#import "../vo/du_lieu.h"
#include <cstdio>

static NSString* g;
static void Ghi(NSString* t, int byte) {
  NSString* p = [g stringByAppendingPathComponent:t];
  [NSFileManager.defaultManager createDirectoryAtPath:p.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
  [[NSMutableData dataWithLength:byte] writeToFile:p atomically:NO];
}
static bool Co(NSString* t) { return [NSFileManager.defaultManager fileExistsAtPath:[g stringByAppendingPathComponent:t]]; }
static int loi;
static void Can(bool d, const char* t) { printf("%s %s\n", d ? "dung" : "HONG", t); loi += !d; }

int main() {
  @autoreleasepool {
    g = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    for (NSString* t in @[ @"DARKSOULS.exe", @"dvdbnd0.bdt", @"movWW/a.wmv", @"fmod_event.dll" ]) Ghi([@"app/DuLieu/" stringByAppendingString:t], 100);
    Ghi(@"trong/x", 1);
    NSString *app = [g stringByAppendingPathComponent:@"app/DuLieu"], *docs = [g stringByAppendingPathComponent:@"docs"];
    Can(TimGame(app, 0) != nil, "tim thay du lieu trong app");
    Can(TimGame([g stringByAppendingPathComponent:@"trong"], 0) == nil, "app khong kem du lieu: nil");
    Can(TimGame([g stringByAppendingPathComponent:@"khong_co"], 2) == nil, "thu muc khong ton tai: nil");
    unsigned long long b = 0;
    Can(FileThua(app, app, &b).count == 0, "khong bao gio xoa ban trong app");
    // Dữ liệu cũ chép thẳng vào Documents, cạnh save và nhật ký: trường hợp dễ xoá nhầm nhất.
    for (NSString* t in @[ @"DARKSOULS.exe", @"dvdbnd0.bdt", @"movWW/a.wmv", @"Save/darksouls/DRAKS0005.sl2", @"ds_log.txt" ]) Ghi([@"docs/" stringByAppendingString:t], 100);
    Ghi(@"docs/fmod_event.dll", 99);
    NSString* cu = TimGame(docs, 2);
    Can([cu isEqualToString:docs], "tim thay ban cu trong Documents");
    NSArray* ds = FileThua(cu, app, &b);
    Can(ds.count == 3 && b == 300, "3 file trung, 300 byte");
    Can(XoaFile(cu, ds) == 3 && !Co(@"docs/DARKSOULS.exe") && !Co(@"docs/dvdbnd0.bdt") && !Co(@"docs/movWW/a.wmv"), "xoa dung 3 file");
    Can(Co(@"docs/Save/darksouls/DRAKS0005.sl2") && Co(@"docs/ds_log.txt") && Co(@"docs/fmod_event.dll"), "con save, nhat ky, file khac co");
    Can(TimGame(docs, 2) == nil, "lan sau khong hoi nua");
    Can(Co(@"app/DuLieu/DARKSOULS.exe") && Co(@"app/DuLieu/dvdbnd0.bdt"), "ban trong app con nguyen");
    [NSFileManager.defaultManager removeItemAtPath:g error:nil];
  }
  printf(loi ? "HONG %d\n" : "XONG\n", loi);
  return loi != 0;
}
