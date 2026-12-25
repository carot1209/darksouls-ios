// Vỏ app iPhone: mở nhật ký, áp cài đặt, tìm dữ liệu game (trong app hoặc trong Documents) rồi chạy game.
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
#include "runtime/platform.h"
#include "cai_dat.h"
#include "du_lieu.h"
#include "tay_cam_ao.h"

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

// Bảng tiến độ khi game tạo shader. Game tạo hết một lượt trên luồng chính trước khung hình đầu, vòng lặp của UIKit
// không chạy nên phải tự đẩy hình lên bằng CATransaction flush. Bộ hẹn giờ chỉ chạy khi vòng lặp chạy lại, tức là
// khi game đã vẽ tiếp: lúc đó cất bảng đi.
static constexpr int kTongShader = 1455;  // số shader trong dữ liệu game
static UIWindow* g_bang;
static UILabel* g_chu;
static UIProgressView* g_vach;
static int g_so_shader;
static CFAbsoluteTime g_dau, g_cuoi, g_ve;

@interface NgangVC : UIViewController
@end
@implementation NgangVC
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
@end

static void MoBang() {
  UIWindowScene* canh = nil;
  for (UIScene* s in UIApplication.sharedApplication.connectedScenes)
    if ([s isKindOfClass:UIWindowScene.class]) canh = (UIWindowScene*)s;
  if (!canh) return;
  g_bang = [[UIWindow alloc] initWithWindowScene:canh];
  g_bang.windowLevel = UIWindowLevelNormal + 1;
  g_bang.userInteractionEnabled = NO;
  g_bang.rootViewController = [NgangVC new];
  UIView* v = g_bang.rootViewController.view;
  v.backgroundColor = UIColor.blackColor;
  const CGSize k = g_bang.bounds.size;
  v.frame = CGRectMake(0, 0, k.width, k.height);
  g_chu = [[UILabel alloc] initWithFrame:CGRectMake(20, k.height / 2 - 70, k.width - 40, 80)];
  g_chu.numberOfLines = 3;
  g_chu.textAlignment = NSTextAlignmentCenter;
  g_chu.textColor = [UIColor colorWithWhite:0.85 alpha:1];
  g_chu.font = [UIFont systemFontOfSize:17];
  g_vach = [[UIProgressView alloc] initWithFrame:CGRectMake(k.width * 0.25, k.height / 2 + 24, k.width * 0.5, 4)];
  [v addSubview:g_chu];
  [v addSubview:g_vach];
  g_bang.hidden = NO;
  [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer* t) {
    if (CFAbsoluteTimeGetCurrent() - g_cuoi < 0.5) return;
    [t invalidate];
    fprintf(stderr, "shader: %d cai trong %.1f giay\n", g_so_shader, g_cuoi - g_dau);
    g_bang.hidden = YES;
    g_bang = nil;
    g_chu = nil;
    g_vach = nil;
  }];
}

static void CoShader() {
  if (!NSThread.isMainThread) return;
  const CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
  // Vài shader lẻ giữa lúc chơi không mở bảng: chỉ mở khi cả loạt kéo dài quá một giây.
  if (t - g_cuoi > 2 && !g_bang) g_dau = t, g_so_shader = 0;
  g_cuoi = t;
  g_so_shader++;
  if (t - g_dau < 1 || t - g_ve < 0.2) return;
  g_ve = t;
  @autoreleasepool {
    if (!g_bang) MoBang();
    g_chu.text = [NSString stringWithFormat:@"Đang chuẩn bị shader: %d / %d\nLần đầu mất vài phút. "
                                             "Giữ app mở, đừng khoá màn hình.", g_so_shader, kTongShader];
    [g_vach setProgress:MIN(1.0f, float(g_so_shader) / kTongShader) animated:NO];
    [g_bang layoutIfNeeded];
    [CATransaction flush];
  }
}

// Mức nóng của máy, cho nhật ký nhịp khung hình (game/nhip_khung.cpp).
int MucNong() { return int(NSProcessInfo.processInfo.thermalState); }

// Nút bàn phím trên màn hình: báo cho runtime một cái chạm vào cửa sổ game, thứ vốn đã mở và đóng bàn phím của iPhone
// (patches/x86recomp/0005).
static void BanPhim() {
  int n = 0;
  SDL_Window** cua = SDL_GetWindows(&n);
  if (n > 0) {
    SDL_Event e{};
    e.type = SDL_EVENT_FINGER_UP;
    e.tfinger.windowID = SDL_GetWindowID(cua[0]);
    SDL_PushEvent(&e);
  }
  SDL_free(cua);
}

// Bản kèm dữ liệu mà Documents vẫn còn bản chép tay từ trước: hỏi có xoá để lấy lại chỗ không. Chỉ xoá file trùng tên
// và cỡ với bản trong app; chọn để lại thì không hỏi nữa.
static void HoiXoaBanCu(NSString* docs, NSString* moi, NSUserDefaults* ud) {
  if ([ud boolForKey:@"giu_du_lieu_cu"]) return;
  NSString* cu = TimGame(docs, 2);
  if (!cu) return;
  unsigned long long b = 0;
  NSArray<NSString*>* ds = FileThua(cu, moi, &b);
  if (!ds.count) return;
  const std::string chu = [NSString stringWithFormat:@"Dữ liệu game đã nằm sẵn trong app. Bản chép tay trước đây trong Tệp không dùng nữa, "
                                                     "xoá đi thì lấy lại được %.1f GB. Save được giữ nguyên.", b / 1e9].UTF8String;
  const SDL_MessageBoxButtonData nut[] = {{SDL_MESSAGEBOX_BUTTON_ESCAPEKEY_DEFAULT, 0, "Để lại"}, {0, 1, "Xoá bản cũ"}};
  const SDL_MessageBoxData hop = {SDL_MESSAGEBOX_INFORMATION, nullptr, "Xoá dữ liệu bị trùng?", chu.c_str(), 2, nut, nullptr};
  int chon = -1;
  if (!SDL_ShowMessageBox(&hop, &chon)) return;
  if (chon == 1) fprintf(stderr, "xoa du lieu trung trong Documents: %d/%d file, %.0f MB\n", XoaFile(cu, ds), int(ds.count), b / 1e6);
  else if (chon == 0) [ud setBool:YES forKey:@"giu_du_lieu_cu"];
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

  NSString* game = TimGame([NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"DuLieu"], 0);
  const bool trong_app = game != nil;
  if (trong_app) HoiXoaBanCu(docs, game, ud);
  else game = TimGame(docs, 2);
  if (!game) {
    fprintf(stderr, "chua co du lieu game trong Documents\n");
    SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_INFORMATION, "Chưa có dữ liệu game",
                             "Chép cả thư mục game trên máy tính (thư mục có DARKSOULS.exe) vào thư mục của app "
                             "này trong Tệp, rồi mở lại app.", nullptr);
    return 0;
  }
  NSString* fmodex = [NSBundle.mainBundle pathForResource:@"fmodex" ofType:@"dll"];
  fprintf(stderr, "game: %s (%s)\n", game.lastPathComponent.UTF8String, trong_app ? "trong app" : "trong Documents");
  recomp::platform::g_shader_created = CoShader;
  // Vuốt từ mép vào là của game trước, vuốt lần hai mới là của iOS: nút né nằm sát mép dưới.
  SDL_SetHint(SDL_HINT_IOS_HIDE_HOME_INDICATOR, "2");
  BatTayCamAo(BanPhim);
  const int kq = ChayGame(game.fileSystemRepresentation, fmodex ? fmodex.fileSystemRepresentation : "");
  fprintf(stderr, "game thoat, ma %d\n", kq);
  return kq;
}
