// Vỏ app iPhone: mở nhật ký, áp cài đặt, tìm thư mục game trong Documents rồi chạy game.
#import <UIKit/UIKit.h>
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <mach/mach.h>
#include <os/proc.h>
#include <sys/utsname.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <string>

#include "../../game/chay_game.h"
#include "cai_dat.h"

static bool Co(NSString* p) { return [NSFileManager.defaultManager fileExistsAtPath:p]; }

// Thư mục chứa DARKSOULS.exe: Documents, hoặc sâu thêm tối đa hai tầng (chép nguyên thư mục game vào là chạy).
static NSString* TimGame(NSString* goc, int sau) {
  if (Co([goc stringByAppendingPathComponent:@"DARKSOULS.exe"])) return goc;
  if (sau == 0) return nil;
  for (NSString* t in [NSFileManager.defaultManager contentsOfDirectoryAtPath:goc error:nil]) {
    NSString* p = [goc stringByAppendingPathComponent:t];
    BOOL la_thu_muc = NO;
    if ([NSFileManager.defaultManager fileExistsAtPath:p isDirectory:&la_thu_muc] && la_thu_muc)
      if (NSString* r = TimGame(p, sau - 1)) return r;
  }
  return nil;
}

static void MoNhatKy(NSString* docs) {
  NSString* moi = [docs stringByAppendingPathComponent:@"ds_log.txt"];
  NSString* cu = [docs stringByAppendingPathComponent:@"ds_log_truoc.txt"];
  [NSFileManager.defaultManager removeItemAtPath:cu error:nil];
  [NSFileManager.defaultManager moveItemAtPath:moi toPath:cu error:nil];
  freopen(moi.fileSystemRepresentation, "w", stderr);
  setvbuf(stderr, nullptr, _IOLBF, 4096);
  dup2(fileno(stderr), fileno(stdout));
  utsname u{};
  uname(&u);
  fprintf(stderr, "Dark Souls PTDE cho iPhone, ban %s, %s, iOS %s, RAM con %zu MB\n",
          [NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] UTF8String], u.machine,
          UIDevice.currentDevice.systemVersion.UTF8String, os_proc_available_memory() >> 20);
  // Vùng địa chỉ iOS cho app: game giữ chỗ 4 GB, ngăn xếp các luồng và Metal chia nhau phần còn lại.
  task_vm_info_data_t v{};
  mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
  if (task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&v), &n) == KERN_SUCCESS)
    fprintf(stderr, "dia chi: %llu MB, da dung %llu MB\n",
            (unsigned long long)(v.max_address - v.min_address) >> 20, (unsigned long long)v.virtual_size >> 20);
}

int main(int, char**) {
  NSString* docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
  MoNhatKy(docs);
  NSUserDefaults* ud = NSUserDefaults.standardUserDefaults;
  const std::string cd = ApCaiDat([&](const char* k) {
    id v = [ud objectForKey:@(k)];
    return [v respondsToSelector:@selector(intValue)] ? [v intValue] : -1;
  });
  fprintf(stderr, "%s\n", cd.c_str());

  // Save và bộ đệm của game: Documents/Save/darksouls, thấy được trong app Tệp.
  setenv("XDG_DATA_HOME", [docs stringByAppendingPathComponent:@"Save"].fileSystemRepresentation, 1);

  NSString* game = TimGame(docs, 2);
  if (!game) {
    fprintf(stderr, "chua co du lieu game trong Documents\n");
    SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_INFORMATION, "Chưa có dữ liệu game",
                             "Chép cả thư mục game trên máy tính (thư mục có DARKSOULS.exe) vào thư mục của app "
                             "này trong Tệp, rồi mở lại app.", nullptr);
    return 0;
  }
  NSString* fmodex = [NSBundle.mainBundle pathForResource:@"fmodex" ofType:@"dll"];
  fprintf(stderr, "game: %s\n", game.lastPathComponent.UTF8String);
  const int kq = ChayGame(game.fileSystemRepresentation, fmodex ? fmodex.fileSystemRepresentation : "");
  fprintf(stderr, "game thoat, ma %d\n", kq);
  return kq;
}
