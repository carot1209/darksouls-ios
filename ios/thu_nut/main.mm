// Thử lớp nút màn hình trong máy giả lập, không có game: chạm giả, kiểm game nhận được gì, chụp hình.
// Kết quả nằm ở Documents: ket_qua.txt (dòng cuối là XONG hay HONG) và các hình PNG.
#include "../vo/tay_cam_ao.mm"

#include <string>

static std::string g_nhan;  // những gì "game" nhận được
static int g_loi, g_so_phim;
static bool g_tay_cam_that;
static FILE* g_ra;

namespace cham {
float g_toc_xoay = 1;
bool g_giu_de_quay = true;
static void Ghi(const char* f, auto... a) { char b[128]; snprintf(b, sizeof b, f, a...); g_nhan += b; }
void Bat(void (*)(float, float)) {}
bool DangDung() { return !g_tay_cam_that; }
void Dem(int* a, int* b, int* c) { *a = *b = *c = 0; }
void Nhan(Nut n, bool x) { Ghi("%c%d ", x ? '+' : '-', int(n)); }
void CanTrai(float x, float y) { Ghi("can(%.2f,%.2f) ", x, y); }
void NhaHet() { Ghi("nhahet "); }
void VuotXuong(const void*, float, float, bool g) { Ghi("vuot%d ", g); }
void VuotDi(const void*, float x, float y) { Ghi("di(%.0f,%.0f) ", x, y); }
void VuotNha(const void*) { Ghi("nha "); }
}  // namespace cham

static void Kiem(const char* ten, const std::string& dung) {
  const bool ok = g_nhan == dung;
  g_loi += !ok;
  fprintf(g_ra, "%s %s: %s%s%s\n", ok ? "DUNG" : "SAI ", ten, g_nhan.c_str(), ok ? "" : "   can: ", ok ? "" : dung.c_str());
  g_nhan.clear();
}
static void KiemDung(const char* ten, bool ok) { g_loi += !ok; fprintf(g_ra, "%s %s\n", ok ? "DUNG" : "SAI ", ten); }
static NSString* Tep(NSString* t) {
  return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:t];
}
static void Chup(NSString* ten) {
  UIWindow* w = g_lop.window;
  UIImage* h = [[[UIGraphicsImageRenderer alloc] initWithBounds:w.bounds] imageWithActions:^(UIGraphicsImageRendererContext*) {
    [w drawViewHierarchyInRect:w.bounds afterScreenUpdates:YES];
  }];
  [UIImagePNGRepresentation(h) writeToFile:Tep(ten) atomically:YES];
}
static CGPoint Cho(int i) { return CGPointMake(g_vt[i].x * g_lop.bounds.size.width, g_vt[i].y * g_lop.bounds.size.height); }
static CGPoint Dich(CGPoint p, CGFloat x, CGFloat y) { return CGPointMake(p.x + x, p.y + y); }

static void Thu() {
  DSTayCam* t = g_lop;
  const CGSize z = t.bounds.size;
  id a = @"ngon a", b = @"ngon b", c = @"ngon c";
  fprintf(g_ra, "man hinh %.0fx%.0f, tai tho %.0f\n", z.width, z.height, t.safeAreaInsets.left);
  Chup(@"1_mac_dinh.png");
  g_nhan.clear();

  // Không nút nào chồng lên nút nào, và nút nào cũng nằm trọn trong màn hình.
  bool chong = false, ngoai = false;
  for (int i = 0; i < P_SO; i++) {
    const CGPoint p = Cho(i);
    const CGFloat r = kPhan[i].co * g_vt[i].s / 2;
    if (p.x < r || p.y < r || p.x > z.width - r || p.y > z.height - r) ngoai = true, fprintf(g_ra, "  ra ngoai: %s\n", kPhan[i].ma);
    for (int j = 0; j < i; j++) {
      const CGPoint q = Cho(j);
      if (hypot(p.x - q.x, p.y - q.y) < r + kPhan[j].co * g_vt[j].s / 2)
        chong = true, fprintf(g_ra, "  chong nhau: %s %s\n", kPhan[i].ma, kPhan[j].ma);
    }
  }
  KiemDung("khong nut nao chong nhau", !chong);
  KiemDung("moi nut nam trong man hinh", !ngoai);
  // Cả màn hình đều nhận chạm.
  bool het = true;
  for (int i = 1; i < 40; i++)
    for (int j = 1; j < 20; j++)
      het &= [t.window hitTest:CGPointMake(z.width * i / 40, z.height * j / 20) withEvent:nil] == t;
  KiemDung("ca man hinh nhan cham", het);

  // Như SDL khi game tạo lớp Metal: khung hình mới thay khung cũ của bộ điều khiển, gắn lại lên trên cùng cửa sổ.
  UIWindow* cua = t.window;
  const CGPoint giua = CGPointMake(z.width / 2, z.height / 2);
  for (int lan = 0; lan < 2; lan++) {
    UIViewController* vc = cua.rootViewController;
    UIView* khung = [[UIView alloc] initWithFrame:cua.bounds];
    khung.backgroundColor = [UIColor colorWithRed:0.20 green:0.26 blue:0.33 alpha:1];
    [vc.view removeFromSuperview];
    vc.view = khung;
    cua.rootViewController = nil;
    cua.rootViewController = vc;
    [cua layoutIfNeeded];
    KiemDung("khung hinh moi che mat nut (loi cua 0.9)", [cua hitTest:giua withEvent:nil] != t);
    if (!lan) Chup(@"5_bi_che.png");
    MoiNhip();
    KiemDung("nut len lai tren cung", [cua hitTest:giua withEvent:nil] == t && !t.hidden);
  }
  Chup(@"6_len_lai.png");
  const NSUInteger truoc = [cua.subviews indexOfObjectIdenticalTo:t];
  MoiNhip();
  KiemDung("dang o tren roi thi khong dong vao", [cua.subviews indexOfObjectIdenticalTo:t] == truoc);

  for (int i = 0; i < P_SO; i++) {
    if (kPhan[i].nut < 0) continue;
    [t xuong:a tai:Cho(i)];
    [t len:a tai:Cho(i)];
    Kiem(kPhan[i].ma, "+" + std::to_string(kPhan[i].nut) + " -" + std::to_string(kPhan[i].nut) + " ");
  }
  // Cần trái, giữ nút né và vuốt camera cùng lúc bằng ba ngón.
  [t xuong:a tai:Cho(P_CAN)];
  [t di:a tai:Dich(Cho(P_CAN), 0, -80)];
  Kiem("can trai", "can(0.00,0.00) can(0.00,1.00) ");
  [t xuong:b tai:Cho(P_B)];
  const CGPoint o = CGPointMake(z.width * 0.5, z.height * 0.6);
  [t xuong:c tai:o];
  [t di:c tai:Dich(o, 2, 0)];
  [t di:c tai:Dich(o, 10, 0)];
  [t di:c tai:Dich(o, 60, -5)];
  Chup(@"2_ba_ngon.png");
  char dung[200];
  snprintf(dung, sizeof dung, "+%d vuot1 di(%.0f,%.0f) ", cham::B, o.x + 60, o.y - 5);
  Kiem("giu ne + vuot", dung);
  [t len:c tai:Dich(o, 60, -5)];
  [t len:b tai:Cho(P_B)];
  [t len:a tai:Dich(Cho(P_CAN), 0, -80)];
  snprintf(dung, sizeof dung, "di(%.0f,%.0f) nha -%d can(0.00,0.00) ", o.x + 60, o.y - 5, cham::B);
  Kiem("nha ca ba", dung);
  // Bấm hơi trượt ngón thì không xoay; giữ khiên rồi kéo thì xoay.
  const CGPoint k = Cho(P_LB);
  [t xuong:a tai:k];
  [t di:a tai:Dich(k, -10, 6)];
  [t di:a tai:Dich(k, -30, 0)];
  [t di:a tai:Dich(k, -50, 0)];
  [t len:a tai:Dich(k, -50, 0)];
  snprintf(dung, sizeof dung, "+%d vuot0 di(%.0f,%.0f) di(%.0f,%.0f) nha -%d ", cham::LB, k.x - 50, k.y, k.x - 50, k.y, cham::LB);
  Kiem("giu khien + keo", dung);
  // Chạm đúp cần trái: L3.
  for (int i = 0; i < 2; i++) [t xuong:a tai:Cho(P_CAN)], [t len:a tai:Cho(P_CAN)];
  snprintf(dung, sizeof dung, "can(0.00,0.00) can(0.00,0.00) +%d can(0.00,0.00) can(0.00,0.00) -%d ", cham::L3, cham::L3);
  Kiem("cham dup can", dung);
  [t xuong:a tai:Cho(P_PHIM)];
  [t len:a tai:Cho(P_PHIM)];
  KiemDung("nut ban phim", g_so_phim == 1);
  g_nhan.clear();

  // Chỉnh bố cục: dời nút X, lưu, đọc lại.
  [t xuong:a tai:Cho(P_CHINH)];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    KiemDung("giu nut giua 0,5 giay mo bang chinh", t.subviews.lastObject.frame.size.width == 340 && !t.subviews.lastObject.hidden);
    const CGPoint x = Cho(P_X), moi = CGPointMake(z.width * 0.45, z.height * 0.4);
    [t xuong:b tai:x];
    [t di:b tai:moi];
    [t len:b tai:moi];
    Chup(@"3_bang_chinh.png");
    g_vt[P_X].x = 0;
    [t docLai];
    KiemDung("bo cuc luu lai duoc", hypot(Cho(P_X).x - moi.x, Cho(P_X).y - moi.y) < 1);
    [t xong];
    g_nhan.clear();
    Chup(@"4_da_doi.png");
    [t xuong:b tai:moi];
    [t len:b tai:moi];
    char d[32];
    snprintf(d, sizeof d, "+%d -%d ", cham::X, cham::X);
    Kiem("X o cho moi", d);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"nut_bo_cuc"];
    // Tay cầm thật cắm vào giữa lúc đang giữ nút.
    [t xuong:b tai:Cho(P_RB)];
    g_nhan.clear();
    g_tay_cam_that = true;
    MoiNhip();
    KiemDung("co tay cam that thi an", t.hidden);
    Chup(@"7_tay_cam_that.png");
    Kiem("va nha het nut", "-" + std::to_string(cham::RB) + " nhahet ");
    fprintf(g_ra, "%s, %d loi\n", g_loi ? "HONG" : "XONG", g_loi);
    fclose(g_ra);
    exit(g_loi != 0);
  });
}

@interface VC : UIViewController
@end
@implementation VC
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (BOOL)prefersStatusBarHidden { return YES; }
@end
@interface AD : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow* window;
@end
@implementation AD
- (BOOL)application:(UIApplication*)u didFinishLaunchingWithOptions:(NSDictionary*)o {
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  self.window.rootViewController = [VC new];
  self.window.rootViewController.view.backgroundColor = [UIColor colorWithRed:0.33 green:0.31 blue:0.27 alpha:1];
  [self.window makeKeyAndVisible];
  BatTayCamAo([] { g_so_phim++; });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    if (g_lop) return Thu();
    fprintf(g_ra, "HONG: khong hien lop nut\n");
    exit(1);
  });
  return YES;
}
@end
int main(int c, char** v) {
  @autoreleasepool {
    g_ra = fopen(Tep(@"ket_qua.txt").fileSystemRepresentation, "w");
    setvbuf(g_ra, nullptr, _IOLBF, 4096);
    return UIApplicationMain(c, v, nil, @"AD");
  }
}
