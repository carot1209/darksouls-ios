// Nút trên màn hình: vẽ, nhận chạm, sắp xếp lại. Giữ nút tròn ở giữa cạnh trên 0,5 giây để chỉnh bố cục.
//
// Cần trái và phím mũi tên giống bản Divinity: Original Sin 2 của cùng tác giả. Chỗ ABXY cũ là bốn nút tròn đánh, đánh
// mạnh, đỡ, gạt đòn; nút né ở sát mép dưới. Chỗ nào không có nút thì vuốt là xoay camera. Ngón đang giữ một nút tròn (chạy
// nhanh, giơ khiên) mà kéo đi cũng xoay camera. Có tay cầm thật thì cả lớp này biến mất.
#import "tay_cam_ao.h"

#import <CoreHaptics/CoreHaptics.h>
#import <GameController/GameController.h>
#import <UIKit/UIKit.h>

#include <strings.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>

#include "../../game/cham.h"
#include "hinh_nut.h"

namespace {

enum Kieu { TRON, CAN, MUI_TEN, NHO };
enum { P_RB, P_LB, P_RT, P_LT, P_B, P_X, P_Y, P_A, P_R3, P_CAN, P_LEN, P_XUONG, P_TRAI, P_PHAI, P_BACK, P_START, P_PHIM, P_CHINH, P_SO };
struct Phan { const char* ma; Kieu kieu; int nut; float co; NSString* ten; };  // co: đường kính, điểm, khi tỉ lệ là 1
const Phan kPhan[P_SO] = {
    {"rb", TRON, cham::RB, 60, @"RB - đánh nhẹ"},      {"lb", TRON, cham::LB, 56, @"LB - đỡ"},
    {"rt", TRON, cham::RT, 56, @"RT - đánh mạnh"},     {"lt", TRON, cham::LT, 56, @"LT - gạt đòn"},
    {"b", TRON, cham::B, 64, @"B - né, chạy nhanh"},   {"x", TRON, cham::X, 52, @"X - dùng vật phẩm"},
    {"y", TRON, cham::Y, 52, @"Y - cầm hai tay"},      {"a", TRON, cham::A, 52, @"A - tương tác"},
    {"r3", TRON, cham::R3, 46, @"R3 - khoá mục tiêu"}, {"can", CAN, -1, 124, @"cần trái"},
    {"len", MUI_TEN, cham::LEN, 40, @"phím lên"},      {"xuong", MUI_TEN, cham::XUONG, 40, @"phím xuống"},
    {"trai", MUI_TEN, cham::TRAI, 40, @"phím trái"},   {"phai", MUI_TEN, cham::PHAI, 40, @"phím phải"},
    {"back", NHO, cham::BACK, 34, @"Back"},            {"start", NHO, cham::START, 34, @"Start"},
    {"phim", NHO, -1, 34, @"bàn phím"},                {"chinh", NHO, -1, 40, @"nút chỉnh này"},
};
struct ViTri { float x, y, s; bool an; };  // x, y: phần của màn hình 0..1; s: tỉ lệ
ViTri g_vt[P_SO];
float g_mo = 0.75f;
int g_rung = 1;  // 0 tắt, 1 nhẹ, 2 vừa
void (*g_ban_phim)();

// L, R: phần bị tai thỏ che. Số đo theo màn hình 896 x 414 của iPhone 11 Pro Max nằm ngang.
void MacDinh(float W, float H, float L, float R) {
  const float k = fminf(H / 414, 1.6f), l = L + 86 * k, r = W - R - 90 * k, d = 50 * k, y = 184 * k;
  const float at[P_SO][2] = {
      {r, y + d}, {r + d, y}, {r - d, y}, {r, y - d},                       // chỗ A, B, X, Y của tay cầm thường
      {r - 18 * k, 362 * k}, {r - 122 * k, 288 * k}, {r + 60 * k, 308 * k}, {r - 104 * k, 368 * k},
      {r - 84 * k, 96 * k}, {l, 196 * k},
      {l - 16 * k, 372 * k}, {l + 32 * k, 372 * k}, {l - 64 * k, 372 * k}, {l + 80 * k, 372 * k},
      {W / 2 - 58 * k, 46 * k}, {W / 2 + 58 * k, 46 * k}, {W / 2 + 108 * k, 46 * k}, {W / 2, 26 * k}};
  for (int i = 0; i < P_SO; i++) g_vt[i] = {at[i][0] / W, at[i][1] / H, k, false};
}
void Kep(ViTri& p) {
  p.x = fminf(fmaxf(p.x, 0.02f), 0.98f), p.y = fminf(fmaxf(p.y, 0.03f), 0.97f), p.s = fminf(fmaxf(p.s, 0.5f), 2.2f);
}
void Luu() {
  NSMutableDictionary* d = [NSMutableDictionary dictionary];
  for (int i = 0; i < P_SO; i++) d[@(kPhan[i].ma)] = @[ @(g_vt[i].x), @(g_vt[i].y), @(g_vt[i].s), @(g_vt[i].an) ];
  NSUserDefaults* u = NSUserDefaults.standardUserDefaults;
  [u setObject:d forKey:@"nut_bo_cuc"];
  [u setObject:@{@"mo" : @(g_mo), @"rung" : @(g_rung), @"toc" : @(cham::g_toc_xoay), @"giu" : @(cham::g_giu_de_quay)} forKey:@"nut_chung"];
}
bool So(id v) { return [v isKindOfClass:NSNumber.class] && std::isfinite([v doubleValue]); }
void DocBoCuc() {  // sau MacDinh; mục nào hỏng hay thiếu thì giữ mặc định
  NSDictionary* d = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"nut_bo_cuc"];
  for (int i = 0; i < P_SO; i++) {
    NSArray* a = d[@(kPhan[i].ma)];
    if (![a isKindOfClass:NSArray.class] || a.count != 4 || !So(a[0]) || !So(a[1]) || !So(a[2]) || !So(a[3])) continue;
    g_vt[i] = {[a[0] floatValue], [a[1] floatValue], [a[2] floatValue], [a[3] boolValue] && i != P_CHINH};
    Kep(g_vt[i]);
  }
}
void DocChung() {
  NSDictionary* d = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"nut_chung"];
  if (So(d[@"mo"])) g_mo = fminf(fmaxf([d[@"mo"] floatValue], 0.15f), 1);
  if (So(d[@"rung"])) g_rung = MIN(MAX([d[@"rung"] intValue], 0), 2);
  if (So(d[@"toc"])) cham::g_toc_xoay = fminf(fmaxf([d[@"toc"] floatValue], 0.3f), 3);
  if (So(d[@"giu"])) cham::g_giu_de_quay = [d[@"giu"] boolValue];
}

// Nút nằm dưới ngón tay: gần nhất tính theo cỡ của nó. Vùng nhận rộng hơn hình vẽ một chút.
int Trung(CGPoint p, CGSize z, bool dang_chinh) {
  int chon = -1;
  float gan = 1;
  for (int i = 0; i < P_SO; i++) {
    if (g_vt[i].an && !dang_chinh) continue;
    const float r = kPhan[i].co * g_vt[i].s / 2 + (kPhan[i].kieu == CAN ? 20 : kPhan[i].kieu == NHO ? 6 : 9);
    const float d = hypotf(p.x - g_vt[i].x * z.width, p.y - g_vt[i].y * z.height) / r;
    if (d <= gan) gan = d, chon = i;
  }
  return chon;
}

// ---------- hình ----------
// Đọc một chuỗi của hinh_nut.h và vẽ vào khung (x, y, canh x canh).
void VeHinh(const char* s, CGFloat x, CGFloat y, CGFloat canh, UIColor* muc) {
  CGContextRef g = UIGraphicsGetCurrentContext();
  CGContextSaveGState(g);
  CGContextTranslateCTM(g, x, y);
  CGContextScaleCTM(g, canh / 24, canh / 24);
  [muc setFill];
  [muc setStroke];
  UIBezierPath* p = nil;
  CGFloat net = 0;
  auto ve = [&] {
    if (!p) return;
    if (net > 0) {
      p.lineWidth = net, p.lineCapStyle = kCGLineCapRound, p.lineJoinStyle = kCGLineJoinRound;
      [p stroke];
    } else {
      p.usesEvenOddFillRule = YES;
      [p fill];
    }
    p = nil;
  };
  while (*s) {
    const char c = *s++;
    if (c == ' ') continue;
    double v[6];
    int n = 0;
    const int can = c == 'C' ? 6 : c == 'O' ? 3 : c == 'M' || c == 'L' ? 2 : c == 'S' ? 1 : 0;
    for (char* het; n < can; n++, s = het) v[n] = strtod(s, &het);
    switch (c) {
      case 'F': ve(); p = [UIBezierPath bezierPath], net = 0; break;
      case 'S': ve(); p = [UIBezierPath bezierPath], net = v[0]; break;
      case 'M': [p moveToPoint:CGPointMake(v[0], v[1])]; break;
      case 'L': [p addLineToPoint:CGPointMake(v[0], v[1])]; break;
      case 'C': [p addCurveToPoint:CGPointMake(v[4], v[5]) controlPoint1:CGPointMake(v[0], v[1]) controlPoint2:CGPointMake(v[2], v[3])]; break;
      case 'O': [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(v[0] - v[2], v[1] - v[2], v[2] * 2, v[2] * 2)]]; break;
      case 'Z': [p closePath]; break;
      default: break;  // E: phần đục thủng, nối tiếp vào đường đang có
    }
  }
  ve();
  CGContextRestoreGState(g);
}
void VeTron(CGRect r, bool sang, CGFloat vien) {
  UIBezierPath* p = [UIBezierPath bezierPathWithOvalInRect:r];
  [[UIColor colorWithWhite:sang ? 0.85 : 0.06 alpha:sang ? 0.55 : 0.42] setFill];
  [p fill];
  [[UIColor colorWithWhite:1 alpha:vien] setStroke];
  p.lineWidth = 1.6;
  [p stroke];
}

// ---------- rung ----------
void RungCham() {
  if (!g_rung) return;
  static UIImpactFeedbackGenerator* may[3];
  const int k = g_rung;
  if (!may[k]) may[k] = [[UIImpactFeedbackGenerator alloc] initWithStyle:k == 1 ? UIImpactFeedbackStyleLight : UIImpactFeedbackStyleMedium];
  [may[k] impactOccurredWithIntensity:k == 1 ? 0.55 : 0.85];
  [may[k] prepare];
}
dispatch_queue_t HangRung() {
  static dispatch_queue_t q = dispatch_queue_create("ds.rung", DISPATCH_QUEUE_SERIAL);
  return q;
}
// Ba biến này chỉ dùng trên HangRung.
CHHapticEngine* g_dong_co;
id<CHHapticPatternPlayer> g_phat;
float g_muc;
void DatRung(float muc) {
  if (muc < 0.03f) muc = 0;
  if (muc == g_muc || (muc && std::fabs(muc - g_muc) < 0.02f && g_muc)) return;
  if (!muc) {
    [g_phat stopAtTime:0 error:nil];
    g_phat = nil, g_muc = 0;
    return;
  }
  if (!g_dong_co) {
    if (!CHHapticEngine.capabilitiesForHardware.supportsHaptics) return;
    g_dong_co = [[CHHapticEngine alloc] initAndReturnError:nil];
    g_dong_co.playsHapticsOnly = YES;  // không đụng tới tiếng của game
    g_dong_co.autoShutdownEnabled = YES;
    void (^mat)(void) = ^{ dispatch_async(HangRung(), ^{ g_phat = nil, g_muc = 0; }); };
    g_dong_co.stoppedHandler = ^(CHHapticEngineStoppedReason) { mat(); };
    g_dong_co.resetHandler = mat;
  }
  if (!g_phat) {
    CHHapticEvent* e = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous
        parameters:@[ [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:1],
                      [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.3] ]
        relativeTime:0 duration:30];
    CHHapticPattern* m = [[CHHapticPattern alloc] initWithEvents:@[ e ] parameters:@[] error:nil];
    if (![g_dong_co startAndReturnError:nil] || !(g_phat = [g_dong_co createPlayerWithPattern:m error:nil])) return;
    [g_phat startAtTime:0 error:nil];
  }
  CHHapticDynamicParameter* t = [[CHHapticDynamicParameter alloc] initWithParameterID:CHHapticDynamicParameterIDHapticIntensityControl value:muc relativeTime:0];
  [g_phat sendParameters:@[ t ] atTime:0 error:nil];
  g_muc = muc;
}

}  // namespace

void RungTayCamAo(float trai, float phai) {
  const float he_so[] = {0, 0.4f, 0.75f}, muc = fminf(fmaxf(trai, phai), 1) * he_so[g_rung];
  dispatch_async(HangRung(), ^{ @autoreleasepool { DatRung(muc); } });
}

// ---------- một nút ----------
@interface DSNut : UIView {
 @public
  int phan;
  BOOL sang, chon;
}
@end
@implementation DSNut
- (void)drawRect:(CGRect)full {
  const CGRect r = CGRectInset(self.bounds, 2, 2);
  const CGFloat w = r.size.width, cx = CGRectGetMidX(r), cy = CGRectGetMidY(r);
  UIColor* muc = sang ? UIColor.blackColor : UIColor.whiteColor;
  const Phan& p = kPhan[phan];
  VeTron(r, sang && p.kieu != CAN, p.kieu == CAN ? 0.45 : 0.75);
  if (p.kieu == TRON) {
    NSString* ten = [@(p.ma) uppercaseString];
    for (const HinhNut& h : kHinh)
      if (!strcasecmp(h.nut, p.ma)) VeHinh(h.hinh, cx - w * 0.25, r.origin.y + w * 0.10, w * 0.50, muc);
    NSDictionary* a = @{NSFontAttributeName : [UIFont systemFontOfSize:w * 0.21 weight:UIFontWeightHeavy], NSForegroundColorAttributeName : muc};
    const CGSize z = [ten sizeWithAttributes:a];
    [ten drawAtPoint:CGPointMake(cx - z.width / 2, r.origin.y + w * 0.76 - z.height / 2) withAttributes:a];
  } else if (p.kieu == MUI_TEN) {
    const CGFloat v[4][2] = {{0, -1}, {0, 1}, {-1, 0}, {1, 0}}, t = w * 0.19, x = v[phan - P_LEN][0], y = v[phan - P_LEN][1];
    UIBezierPath* g = [UIBezierPath bezierPath];
    [g moveToPoint:CGPointMake(cx + x * t, cy + y * t)];
    [g addLineToPoint:CGPointMake(cx - x * t * 0.7 + y * t, cy - y * t * 0.7 + x * t)];
    [g addLineToPoint:CGPointMake(cx - x * t * 0.7 - y * t, cy - y * t * 0.7 - x * t)];
    [g closePath];
    [muc setFill];
    [g fill];
  } else if (p.kieu == NHO) {
    NSString* ten = phan == P_BACK ? @"square.on.square" : phan == P_START ? @"line.horizontal.3" : phan == P_PHIM ? @"keyboard" : @"slider.horizontal.3";
    UIImage* h = [[UIImage systemImageNamed:ten withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:w * 0.42 weight:UIImageSymbolWeightSemibold]]
        imageWithTintColor:muc renderingMode:UIImageRenderingModeAlwaysOriginal];
    [h drawAtPoint:CGPointMake(cx - h.size.width / 2, cy - h.size.height / 2)];
  }
  if (chon) {
    UIBezierPath* g = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 1, 1) cornerRadius:8];
    [UIColor.systemYellowColor setStroke];
    g.lineWidth = 2;
    [g stroke];
  }
}
@end
@interface DSNum : UIView  // núm của cần trái: dời chỗ chứ không vẽ lại
@end
@implementation DSNum
- (void)drawRect:(CGRect)full {
  const CGRect r = CGRectInset(self.bounds, 2, 2);
  VeTron(r, false, 0.75);
  UIBezierPath* g = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(r, r.size.width * 0.14, r.size.width * 0.14)];
  [[UIColor colorWithWhite:1 alpha:0.35] setStroke];
  g.lineWidth = 1.2;
  [g stroke];
}
@end

// ---------- cả lớp ----------
struct NgonTay { int phan; CGPoint dau; BOOL dang_xoay; };  // phan -1: ngón ở chỗ trống

@interface DSTayCam : UIView {
  DSNut* nut[P_SO];
  DSNum* num;
  int dang_giu[P_SO];  // số ngón đang giữ từng nút
  double can_xuong, can_cham;
  CGPoint can_dau;
  BOOL can_an;  // chạm đúp cần: L3
  BOOL dang_chinh, giu_chinh;
  int chon;
  CGPoint lech, bang_lech;
  UIView* bang;
  UILabel* tieu_de;
  UISlider *t_co, *t_mo, *t_toc;
  UIButton *b_an, *b_rung, *b_quay, *b_lai;
  CGSize cu;
}
@property(nonatomic, strong) NSMapTable* ngon;
@end
@implementation DSTayCam
- (instancetype)initWithFrame:(CGRect)f {
  if (!(self = [super initWithFrame:f])) return nil;
  self.multipleTouchEnabled = YES;
  self.opaque = NO;
  self.backgroundColor = UIColor.clearColor;
  self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  self.accessibilityIdentifier = @"DSTayCam";
  self.ngon = [NSMapTable strongToStrongObjectsMapTable];
  chon = -1;
  for (int i = 0; i < P_SO; i++) {
    DSNut* n = nut[i] = [DSNut new];
    n->phan = i;
    n.opaque = NO, n.userInteractionEnabled = NO, n.contentMode = UIViewContentModeRedraw;
    [self addSubview:n];
  }
  num = [DSNum new];
  num.opaque = NO, num.userInteractionEnabled = NO, num.contentMode = UIViewContentModeRedraw;
  [self addSubview:num];
  return self;
}
- (void)docLai {
  const CGSize z = self.bounds.size;
  MacDinh(z.width, z.height, self.safeAreaInsets.left, self.safeAreaInsets.right);
  DocBoCuc();
  [self dat];
}
- (void)layoutSubviews {
  [super layoutSubviews];
  const CGSize z = self.bounds.size;
  if (z.width < z.height || z.height < 100 || CGSizeEqualToSize(cu, z)) return;
  cu = z;
  [self docLai];
}
- (void)safeAreaInsetsDidChange {
  [super safeAreaInsetsDidChange];
  if (self.bounds.size.width > self.bounds.size.height && !dang_chinh) [self docLai];
}
- (void)dat {
  const CGSize z = self.bounds.size;
  for (int i = 0; i < P_SO; i++) {
    const CGFloat c = kPhan[i].co * g_vt[i].s;
    nut[i].bounds = CGRectMake(0, 0, c, c);
    nut[i].center = CGPointMake(g_vt[i].x * z.width, g_vt[i].y * z.height);
  }
  const CGFloat c = kPhan[P_CAN].co * g_vt[P_CAN].s * 0.54;
  num.bounds = CGRectMake(0, 0, c, c);
  num.center = nut[P_CAN].center;
  bang.center = CGPointMake(z.width / 2 + bang_lech.x, z.height * 0.56 + bang_lech.y);
  [self veLai];
}
- (void)veLai {
  for (int i = 0; i < P_SO; i++) {
    const BOOL an = g_vt[i].an;
    nut[i].hidden = an && !dang_chinh;
    nut[i].alpha = dang_chinh ? (an ? 0.18 : fmaxf(g_mo, 0.35f)) : kPhan[i].kieu == NHO ? fminf(g_mo, 0.45f) : g_mo;
    nut[i]->chon = dang_chinh && i == chon;
    [nut[i] setNeedsDisplay];
  }
  num.hidden = nut[P_CAN].hidden, num.alpha = nut[P_CAN].alpha;
  self.backgroundColor = dang_chinh ? [UIColor colorWithWhite:0 alpha:0.45] : UIColor.clearColor;
}
// ---------- chạm ----------
- (void)sang:(int)i bat:(BOOL)b {
  nut[i]->sang = b;
  [nut[i] setNeedsDisplay];
}
- (void)can:(CGPoint)p {  // gạt hết 72% bán kính là hết cỡ, nên không phải kéo sát viền
  const CGSize z = self.bounds.size;
  const float r = kPhan[P_CAN].co * g_vt[P_CAN].s / 2 * 0.72f;
  float x = (p.x - g_vt[P_CAN].x * z.width) / r, y = -(p.y - g_vt[P_CAN].y * z.height) / r;
  const float n = hypotf(x, y);
  if (n > 1) x /= n, y /= n;
  if (hypot(p.x - can_dau.x, p.y - can_dau.y) > 12) can_xuong = 0;
  cham::CanTrai(x, y);
  num.center = CGPointMake(nut[P_CAN].center.x + x * r * 0.58, nut[P_CAN].center.y - y * r * 0.58);
}
- (void)nhan:(int)i tai:(CGPoint)p {
  if (i == P_CAN) {
    const double gio = CACurrentMediaTime();
    can_an = gio - can_cham < 0.30, can_xuong = gio, can_dau = p;
    if (can_an) cham::Nhan(cham::L3, true), RungCham();
    [self can:p];
    return;
  }
  if (kPhan[i].nut >= 0) cham::Nhan(cham::Nut(kPhan[i].nut), true);
  else if (i == P_PHIM && g_ban_phim) g_ban_phim();
  RungCham();
  [self sang:i bat:YES];
}
- (void)nha:(int)i {
  if (i == P_CAN) {
    cham::CanTrai(0, 0);
    num.center = nut[P_CAN].center;
    if (can_an) cham::Nhan(cham::L3, false);
    const double gio = CACurrentMediaTime();
    can_cham = !can_an && gio - can_xuong < 0.20 ? gio : 0;  // chỉ chạm nhanh, không kéo, mới tính là lần thứ nhất
    can_an = NO;
    return;
  }
  if (kPhan[i].nut >= 0) cham::Nhan(cham::Nut(kPhan[i].nut), false);
  [self sang:i bat:NO];
}
- (void)nhaHet {
  for (int i = 0; i < P_SO; i++) {
    if (dang_giu[i]) [self nha:i];
    dang_giu[i] = 0;
  }
  [self.ngon removeAllObjects];
  giu_chinh = NO;
  cham::NhaHet();
}
- (NgonTay)ngon:(id)f co:(BOOL*)co {
  NgonTay n{-1, CGPointZero, NO};
  NSValue* v = [self.ngon objectForKey:f];
  *co = v != nil;
  if (v) [v getValue:&n size:sizeof n];
  return n;
}
- (void)ghi:(id)f la:(NgonTay)n { [self.ngon setObject:[NSValue valueWithBytes:&n objCType:@encode(NgonTay)] forKey:f]; }
- (void)giuLau {
  if (!giu_chinh) return;
  giu_chinh = NO;
  RungCham();
  [self chinh:!dang_chinh];
}
- (void)xuong:(id)f tai:(CGPoint)p {
  const CGSize z = self.bounds.size;
  const int i = Trung(p, z, dang_chinh);
  if (dang_chinh) {
    chon = i;
    [self dongBo];
    [self veLai];
    if (i < 0) return;
    lech = CGPointMake(g_vt[i].x * z.width - p.x, g_vt[i].y * z.height - p.y);
    [self.ngon removeAllObjects];
    [self ghi:f la:{i, p, NO}];
    return;
  }
  [self ghi:f la:{i, p, NO}];
  if (i < 0 || dang_giu[i]++) return;
  if (i == P_CHINH) {
    giu_chinh = YES;
    [self sang:i bat:YES];
    [self performSelector:@selector(giuLau) withObject:nil afterDelay:0.5];
    return;
  }
  [self nhan:i tai:p];
}
- (void)di:(id)f tai:(CGPoint)p {
  BOOL co;
  NgonTay n = [self ngon:f co:&co];
  if (!co) return;
  if (dang_chinh) {
    const CGSize z = self.bounds.size;
    ViTri& v = g_vt[n.phan];
    v.x = (p.x + lech.x) / z.width, v.y = (p.y + lech.y) / z.height;
    Kep(v);
    nut[n.phan].center = CGPointMake(v.x * z.width, v.y * z.height);
    if (n.phan == P_CAN) num.center = nut[P_CAN].center;
    return;
  }
  if (n.phan == P_CAN) return [self can:p];
  if (n.phan >= 0 && kPhan[n.phan].kieu != TRON) return;
  if (n.dang_xoay) return cham::VuotDi((__bridge const void*)f, p.x, p.y);
  // Bỏ mấy điểm đầu để chạm nhẹ không làm giật camera; ngón đang bấm nút thì phải kéo hẳn ra mới tính là vuốt.
  if (hypot(p.x - n.dau.x, p.y - n.dau.y) < (n.phan < 0 ? 4 : 16)) return;
  n.dang_xoay = YES;
  [self ghi:f la:n];
  cham::VuotXuong((__bridge const void*)f, p.x, p.y, n.phan < 0);
}
- (void)len:(id)f tai:(CGPoint)p {
  BOOL co;
  const NgonTay n = [self ngon:f co:&co];
  if (!co) return;
  if (n.dang_xoay) cham::VuotDi((__bridge const void*)f, p.x, p.y), cham::VuotNha((__bridge const void*)f);
  [self.ngon removeObjectForKey:f];
  if (dang_chinh) return Luu();
  const int i = n.phan;
  if (i < 0 || (dang_giu[i] > 0 && --dang_giu[i] > 0)) return;
  if (i != P_CHINH) return [self nha:i];
  giu_chinh = NO;  // chạm nhanh nút tròn không làm gì, để khỏi mở bảng nhầm
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(giuLau) object:nil];
  [self sang:i bat:NO];
}
- (void)touchesBegan:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
  for (UITouch* u in t) if (u.view == self) [self xuong:u tai:[u locationInView:self]];
}
- (void)touchesMoved:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
  for (UITouch* u in t) [self di:u tai:[u locationInView:self]];
}
- (void)touchesEnded:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
  for (UITouch* u in t) [self len:u tai:[u locationInView:self]];
}
- (void)touchesCancelled:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e { [self touchesEnded:t withEvent:e]; }
// ---------- bảng chỉnh ----------
- (UIButton*)nutBang:(CGRect)k goi:(SEL)a {
  UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
  b.frame = k;
  b.layer.cornerRadius = 9;
  b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
  b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
  b.titleLabel.adjustsFontSizeToFitWidth = YES;
  [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
  [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
  [bang addSubview:b];
  return b;
}
- (UISlider*)thanh:(NSString*)t y:(CGFloat)y tu:(float)a den:(float)z goi:(SEL)s {
  UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(16, y, 76, 30)];
  l.text = t, l.textColor = UIColor.whiteColor, l.font = [UIFont systemFontOfSize:14];
  [bang addSubview:l];
  UISlider* v = [[UISlider alloc] initWithFrame:CGRectMake(96, y, 228, 30)];
  v.minimumValue = a, v.maximumValue = z;
  [v addTarget:self action:s forControlEvents:UIControlEventValueChanged];
  [v addTarget:self action:@selector(luu) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
  [bang addSubview:v];
  return v;
}
static void Chu(UIButton* b, NSString* t) {  // nút kiểu hệ thống đổi chữ có hiệu ứng mờ dần, có lúc để trống chữ
  [UIView performWithoutAnimation:^{ [b setTitle:t forState:UIControlStateNormal]; [b layoutIfNeeded]; }];
}
- (void)dungBang {
  bang = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 258)];
  bang.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.94];
  bang.layer.cornerRadius = 16;
  tieu_de = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 316, 34)];
  tieu_de.textColor = UIColor.whiteColor, tieu_de.textAlignment = NSTextAlignmentCenter;
  tieu_de.numberOfLines = 2, tieu_de.font = [UIFont systemFontOfSize:13];
  [bang addSubview:tieu_de];
  t_co = [self thanh:@"Cỡ" y:46 tu:0.5 den:2.2 goi:@selector(doiCo)];
  t_mo = [self thanh:@"Độ rõ" y:84 tu:0.15 den:1 goi:@selector(doiMo)];
  t_toc = [self thanh:@"Tốc xoay" y:122 tu:0.3 den:3 goi:@selector(doiToc)];
  b_an = [self nutBang:CGRectMake(12, 164, 92, 36) goi:@selector(doiAn)];
  b_rung = [self nutBang:CGRectMake(110, 164, 92, 36) goi:@selector(doiRung)];
  b_quay = [self nutBang:CGRectMake(208, 164, 120, 36) goi:@selector(doiQuay)];
  b_lai = [self nutBang:CGRectMake(12, 210, 155, 36) goi:@selector(datLai)];
  UIButton* x = [self nutBang:CGRectMake(173, 210, 155, 36) goi:@selector(xong)];
  x.backgroundColor = [UIColor colorWithRed:0.15 green:0.55 blue:0.25 alpha:1];
  Chu(x, @"Xong");
  [bang addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(keoBang:)]];
  [self addSubview:bang];
}
- (void)keoBang:(UIPanGestureRecognizer*)g {
  const CGPoint d = [g translationInView:self];
  const CGSize z = self.bounds.size;
  [g setTranslation:CGPointZero inView:self];
  bang_lech.x = fmin(fmax(bang_lech.x + d.x, -z.width / 2 + 60), z.width / 2 - 60);
  bang_lech.y = fmin(fmax(bang_lech.y + d.y, -z.height * 0.5), z.height * 0.4);
  bang.center = CGPointMake(z.width / 2 + bang_lech.x, z.height * 0.56 + bang_lech.y);
}
- (void)dongBo {
  tieu_de.text = chon < 0 ? @"Kéo nút để dời, chạm một nút để chỉnh riêng nút đó. Bảng này cũng kéo được."
                          : [@"Đang chọn: " stringByAppendingString:kPhan[chon].ten];
  t_co.value = g_vt[chon < 0 ? P_CAN : chon].s;
  t_mo.value = g_mo, t_toc.value = cham::g_toc_xoay;
  const BOOL duoc = chon >= 0 && chon != P_CHINH;
  b_an.enabled = duoc, b_an.alpha = duoc ? 1 : 0.35;
  Chu(b_an, duoc && g_vt[chon].an ? @"Hiện nút" : @"Ẩn nút");
  Chu(b_rung, @[ @"Rung: tắt", @"Rung: nhẹ", @"Rung: vừa" ][g_rung]);
  Chu(b_quay, cham::g_giu_de_quay ? @"Giữ để quay: bật" : @"Giữ để quay: tắt");
  Chu(b_lai, @"Đặt lại bố cục");
  b_lai.tag = 0;
}
- (void)chinh:(BOOL)v {
  if (v == dang_chinh) return;
  [self nhaHet];
  dang_chinh = v, chon = -1;
  if (v && !bang) [self dungBang];
  bang.hidden = !v;
  nut[P_CHINH]->sang = NO;
  if (v) [self dongBo];
  else Luu();
  [self dat];
}
- (void)luu { Luu(); }
- (void)doiCo {  // không chọn nút nào = đổi cả bộ
  if (chon >= 0) g_vt[chon].s = t_co.value;
  else for (int i = 0; i < P_SO; i++) if (i != P_CHINH) g_vt[i].s = t_co.value;
  [self dat];
}
- (void)doiMo { g_mo = t_mo.value; [self veLai]; }
- (void)doiToc { cham::g_toc_xoay = t_toc.value; }
- (void)doiAn {
  if (chon < 0 || chon == P_CHINH) return;
  g_vt[chon].an = !g_vt[chon].an;
  Luu(); [self dongBo]; [self veLai];
}
- (void)doiRung { g_rung = (g_rung + 1) % 3; RungCham(); Luu(); [self dongBo]; }
- (void)doiQuay { cham::g_giu_de_quay = !cham::g_giu_de_quay; Luu(); [self dongBo]; }
- (void)datLai {  // bấm lần hai mới xoá bố cục đã chỉnh
  if (!b_lai.tag) { b_lai.tag = 1; Chu(b_lai, @"Bấm lần nữa để xoá"); return; }
  [NSUserDefaults.standardUserDefaults removeObjectForKey:@"nut_bo_cuc"];
  chon = -1, g_mo = 0.75f, cham::g_toc_xoay = 1;
  [self docLai]; [self dongBo]; Luu();
}
- (void)xong { [self chinh:NO]; }
@end

static DSTayCam* g_lop;

// Cửa sổ của game: cửa sổ thường trên cùng có bộ điều khiển của SDL; không thấy thì cửa sổ thường trên cùng.
static UIWindow* CuaSoGame() {
  UIWindow *sdl = nil, *khac = nil;
  for (UIScene* s in UIApplication.sharedApplication.connectedScenes)
    if ([s isKindOfClass:UIWindowScene.class])
      for (UIWindow* w in ((UIWindowScene*)s).windows) {
        if (w.hidden || w.windowLevel != UIWindowLevelNormal || !w.rootViewController) continue;
        khac = w;
        if ([NSStringFromClass(w.rootViewController.class) hasPrefix:@"SDL_"]) sdl = w;
      }
  return sdl ?: khac;
}

static void ThongBao(UIWindow* cua, NSString* chu) {  // một dòng chữ, tự tắt sau 5 giây
  UILabel* l = [UILabel new];
  l.text = chu, l.textColor = UIColor.whiteColor, l.textAlignment = NSTextAlignmentCenter;
  l.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
  l.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.9];
  l.layer.cornerRadius = 12, l.clipsToBounds = YES;
  const CGSize z = [l sizeThatFits:cua.bounds.size];
  l.frame = CGRectMake((cua.bounds.size.width - z.width - 36) / 2, 20, z.width + 36, 40);
  l.layer.zPosition = 1;
  [cua addSubview:l];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [l removeFromSuperview]; });
}

static void MoiNhip() {  // 5 lần mỗi giây, luồng chính
  UIWindow* cua = CuaSoGame();
  if (!cua || cua.bounds.size.width < cua.bounds.size.height) return;
  const bool dung = cham::DangDung();
  if (!g_lop) {
    g_lop = [[DSTayCam alloc] initWithFrame:cua.bounds];
    fprintf(stderr, "nut man hinh: san sang, %.0fx%.0f diem, tay cam that %d\n", cua.bounds.size.width, cua.bounds.size.height, !dung);
  }
  // SDL gắn lại khung hình của game lên trên cùng cửa sổ mỗi khi tạo lớp Metal hay đổi khung (setSDLWindow gán lại
  // rootViewController), che mất nút. Nên lúc nào cũng phải kiểm mình còn nằm trên khung hình đó không.
  const NSUInteger minh = g_lop.superview == cua ? [cua.subviews indexOfObjectIdenticalTo:g_lop] : NSNotFound;
  UIView* khung = cua.rootViewController.view;  // có khi UIKit bọc thêm lớp ngoài: lấy lớp nằm ngay trong cửa sổ
  while (khung && khung.superview != cua) khung = khung.superview;
  const NSUInteger cua_game = khung ? [cua.subviews indexOfObjectIdenticalTo:khung] : NSNotFound;
  if (minh == NSNotFound || (cua_game != NSNotFound && minh < cua_game)) {
    static int lan;
    if (lan++ < 20) fprintf(stderr, "nut man hinh: dua len tren khung hinh game (%s)\n", minh == NSNotFound ? "cua so moi" : "bi che");
    g_lop.frame = cua.bounds;
    [cua addSubview:g_lop];
  }
  if (g_lop.hidden == dung) {
    if (!dung) [g_lop chinh:NO], [g_lop nhaHet];
    g_lop.hidden = !dung;
    NSString* ten = GCController.controllers.firstObject.vendorName ?: @"không rõ tên";
    fprintf(stderr, "nut man hinh: %s (%s)\n", dung ? "hien" : "an, dang dung tay cam that", dung ? "" : ten.UTF8String);
    if (!dung) ThongBao(cua, [NSString stringWithFormat:@"Đang dùng tay cầm thật (%@), nút trên màn hình tự ẩn", ten]);
  }
  static int dem, nhan_cu, doc_cu, buoc_cu;
  if (++dem % 150 == 0) {
    int nhan, doc, buoc;
    cham::Dem(&nhan, &doc, &buoc);
    fprintf(stderr, "nut man hinh 30s: bam %d, game hoi %d lan, %d buoc, %s\n", nhan - nhan_cu, doc - doc_cu, buoc - buoc_cu, g_lop.hidden ? "dang an" : "dang hien");
    nhan_cu = nhan, doc_cu = doc, buoc_cu = buoc;
  }
}

void BatTayCamAo(void (*ban_phim)()) {
  g_ban_phim = ban_phim;
  DocChung();
  cham::Bat(RungTayCamAo);
  [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer*) { MoiNhip(); }];
  [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil
                                              usingBlock:^(NSNotification*) { [g_lop nhaHet]; RungTayCamAo(0, 0); }];
}
