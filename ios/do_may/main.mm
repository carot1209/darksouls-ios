// DS Dò Máy: đo trên iPhone thật những điều kiện mà bản port cần, trước khi viết phần khó.
// Tự chạy khi mở app. Kết quả: Documents/do_may.txt (đọc được) và do_may.json.
// Bước nào làm app sập thì lần mở sau bỏ qua bước đó và ghi lại.
#import <Foundation/Foundation.h>
#include <TargetConditionals.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#if !TARGET_OS_SIMULATOR && __has_include(<MetalFX/MetalFX.h>)
#import <MetalFX/MetalFX.h>
#define CO_METALFX 1
#endif
#include <compression.h>
#include <mach/mach.h>
#include <os/proc.h>
#include <sys/sysctl.h>

#include <algorithm>
#include <vector>

#include "do_nen.h"

// ---------------------------------------------------------------- ghi kết quả

static NSMutableString *gChu;
static NSMutableDictionary *gJson;
static dispatch_queue_t gHangGhi;
static void (^gKhiCoDong)(void);

static NSString *TaiLieu(NSString *ten) {
    NSString *d = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [d stringByAppendingPathComponent:ten];
}

static void Ghi(NSString *s) {
    dispatch_sync(gHangGhi, ^{
        [gChu appendFormat:@"%@\n", s];
        // Ghi thẳng xuống file từng dòng: app có sập thì vẫn biết đã tới đâu.
        FILE *f = fopen(TaiLieu(@"do_may.txt").fileSystemRepresentation, "a");
        if (f) {
            fprintf(f, "%s\n", s.UTF8String);
            fclose(f);
        }
    });
    NSLog(@"[do_may] %@", s);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gKhiCoDong) gKhiCoDong();
    });
}
static void GhiC(const char *s) { Ghi([@"  " stringByAppendingString:@(s)]); }

static void GhiJson(NSString *khoa, id giaTri) {
    dispatch_sync(gHangGhi, ^{
        gJson[khoa] = giaTri ?: NSNull.null;
        NSData *d = [NSJSONSerialization dataWithJSONObject:gJson
                                                    options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                      error:nil];
        [d writeToFile:TaiLieu(@"do_may.json") atomically:YES];
    });
}

static double DaDungMB(void) {
    task_vm_info_data_t i;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&i, &n) != KERN_SUCCESS) return 0;
    return double(i.phys_footprint) / 1048576;
}

static NSString *Sysctl(const char *ten) {
    char b[256] = {};
    size_t n = sizeof b - 1;
    return sysctlbyname(ten, b, &n, nullptr, 0) == 0 ? @(b) : @"?";
}

// ---------------------------------------------------------------- các bước

static void BuocMay(void) {
    NSProcessInfo *p = NSProcessInfo.processInfo;
    double con = double(os_proc_available_memory()) / 1048576, dung = DaDungMB();
    Ghi([NSString stringWithFormat:@"  Máy %@, iOS %@, %lu nhân, RAM %llu MB", Sysctl("hw.machine"),
                                   p.operatingSystemVersionString, (unsigned long)p.activeProcessorCount,
                                   p.physicalMemory >> 20]);
    Ghi([NSString stringWithFormat:@"  App được dùng tối đa khoảng %.0f MB (đang dùng %.0f, còn %.0f)", con + dung, dung, con]);
    BOOL lc = NO;
    for (NSString *k in p.environment) lc |= [k hasPrefix:@"LC_"] || [k hasPrefix:@"LIVECONTAINER"];
    lc |= [NSHomeDirectory() containsString:@"LiveContainer"] || [NSBundle.mainBundle.bundlePath containsString:@"LiveContainer"];
    Ghi([NSString stringWithFormat:@"  Chạy qua LiveContainer: %@. Nhiệt %ld, tiết kiệm pin: %@", lc ? @"có" : @"không",
                                   (long)p.thermalState, p.lowPowerModeEnabled ? @"BẬT (số đo sẽ thấp)" : @"tắt"]);
    GhiJson(@"may", @{
        @"may" : Sysctl("hw.machine"),
        @"ios" : p.operatingSystemVersionString,
        @"ram_mb" : @(p.physicalMemory >> 20),
        @"tran_mb" : @(con + dung),
        @"livecontainer" : @(lc),
        @"nhiet" : @(p.thermalState),
        @"tiet_kiem_pin" : @(p.lowPowerModeEnabled)
    });
}

static void BuocDiaChi(void) {
    KetQuaDiaChi k = dn_dia_chi(GhiC);
    GhiJson(@"dia_chi", @{
        @"lon_nhat_gb" : @(k.lon_nhat_gb),
        @"duoc_4gb" : @(k.duoc_4gb),
        @"con_lai_gb" : @(k.con_lai_gb),
        @"trang_kb" : @(k.trang_kb)
    });
}

static void BuocBatLoi(void) {
    int k = dn_bat_loi(GhiC);
    GhiJson(@"bat_loi", @{@"mo_trang" : @((k & 1) != 0), @"nem_ngoai_le" : @((k & 2) != 0)});
}

static void BuocCpu(void) {
    double ns[DN_SO_PHEP_CPU];
    dn_cpu(ns, GhiC);
    NSMutableDictionary *d = [NSMutableDictionary new];
    for (int i = 0; i < DN_SO_PHEP_CPU; i++) d[@(dn_ten_cpu[i])] = @(ns[i]);
    GhiJson(@"cpu_ns", d);
}

static id<MTLDevice> gDev;

static void BuocGpu(void) {
    id<MTLDevice> dev = gDev;
    NSMutableArray *ho = [NSMutableArray new];
    static const struct { const char *ten; NSInteger so; } kHo[] = {
        {"Apple5", 1005},  {"Apple6", 1006},  {"Apple7", 1007},  {"Apple8", 1008}, {"Apple9", 1009},
        {"Common2", 3002}, {"Common3", 3003}, {"Metal3", 5001},  {"Metal4", 5002},
    };
    for (auto &h : kHo)
        if ([dev supportsFamily:(MTLGPUFamily)h.so]) [ho addObject:@(h.ten)];
    BOOL bc = NO;
    if (@available(iOS 16.4, *)) bc = dev.supportsBCTextureCompression;
    Ghi([NSString stringWithFormat:@"  GPU %@: %@", dev.name, [ho componentsJoinedByString:@" "]]);
    Ghi([NSString stringWithFormat:@"  Đọc thẳng DXT/BC: %@. Lọc số thực 32-bit: %@. Bộ đệm lớn nhất %lu MB", bc ? @"được" : @"KHÔNG",
                                   dev.supports32BitFloatFiltering ? @"được" : @"không", (unsigned long)(dev.maxBufferLength >> 20)]);

    static const struct { const char *ten; MTLPixelFormat ma; BOOL ve; } kDang[] = {
        {"ETC2_RGB8", MTLPixelFormatETC2_RGB8, NO},
        {"ETC2_RGB8A1", MTLPixelFormatETC2_RGB8A1, NO},
        {"EAC_RGBA8", MTLPixelFormatEAC_RGBA8, NO},
        {"ASTC_4x4", MTLPixelFormatASTC_4x4_LDR, NO},
        {"ASTC_6x6", MTLPixelFormatASTC_6x6_LDR, NO},
        {"RGBA8", MTLPixelFormatRGBA8Unorm, YES},
        {"BGRA8", MTLPixelFormatBGRA8Unorm, YES},
        {"RGBA16F", MTLPixelFormatRGBA16Float, YES},
        {"RG11B10F", MTLPixelFormatRG11B10Float, YES},
        {"RGB10A2", MTLPixelFormatRGB10A2Unorm, YES},
        {"R32F", MTLPixelFormatR32Float, YES},
        {"RG16F", MTLPixelFormatRG16Float, YES},
        {"R16F", MTLPixelFormatR16Float, YES},
        {"RG16", MTLPixelFormatRG16Unorm, YES},
        {"Depth32F", MTLPixelFormatDepth32Float, YES},
        {"Depth32F_S8", MTLPixelFormatDepth32Float_Stencil8, YES},
        {"Depth16", MTLPixelFormatDepth16Unorm, YES},
    };
    NSMutableArray *hong = [NSMutableArray new];
    for (auto &f : kDang) {
        MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f.ma
                                                                                     width:240 height:240 mipmapped:NO];
        t.storageMode = f.ve ? MTLStorageModePrivate : MTLStorageModeShared;
        t.usage = MTLTextureUsageShaderRead | (f.ve ? MTLTextureUsageRenderTarget : 0);
        if (![dev newTextureWithDescriptor:t]) [hong addObject:@(f.ten)];
    }
    Ghi([NSString stringWithFormat:@"  Tạo texture %lu định dạng: %@", sizeof kDang / sizeof *kDang,
                                   hong.count ? [@"HỎNG " stringByAppendingString:[hong componentsJoinedByString:@" "]] : @"đều được"]);
    BOOL fxS = NO, fxT = NO;
#ifdef CO_METALFX
    if (@available(iOS 16.0, *)) {
        fxS = [MTLFXSpatialScalerDescriptor supportsDevice:dev];
        fxT = [MTLFXTemporalScalerDescriptor supportsDevice:dev];
    }
#endif
    Ghi([NSString stringWithFormat:@"  MetalFX phóng hình: spatial %@, temporal %@", fxS ? @"được" : @"không", fxT ? @"được" : @"không"]);
    GhiJson(@"gpu", @{
        @"ten" : dev.name ?: @"?", @"ho" : ho, @"bc" : @(bc), @"dinh_dang_hong" : hong, @"metalfx_spatial" : @(fxS), @"metalfx_temporal" : @(fxT),
        @"loc_float32" : @(dev.supports32BitFloatFiltering), @"bo_dem_mb" : @(dev.maxBufferLength >> 20)
    });
}

// shaders.bin: tools/shader/dong_goi_shader.py. Chứa shader dịch từ game của người dùng, chỉ được chèn vào
// IPA trên máy họ; bản dựng công khai không có file này và bỏ qua hai bước dưới.
struct MucShader {
    uint64_t hash;
    uint8_t loai, mauRa, ghiSau, dem;
    uint32_t varyings, sampler, viTri, dai, soC;
};
static_assert(sizeof(MucShader) == 32, "khớp với dong_goi_shader.py");
static std::vector<MucShader> gMuc;
static NSData *gMa;                     // mã MSL đã giải nén
static NSMutableArray *gHamShader;      // id<MTLFunction> hoặc NSNull, theo thứ tự gMuc
static id<MTLFunction> gVsChung, gPsChung;

static BOOL NapShader(void) {
    NSString *p = [NSBundle.mainBundle pathForResource:@"shaders" ofType:@"bin"];
    if (!p && [NSFileManager.defaultManager fileExistsAtPath:TaiLieu(@"shaders.bin")]) p = TaiLieu(@"shaders.bin");
    NSData *d = p ? [NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil] : nil;
    if (d.length < 20 || memcmp(d.bytes, "DSSH", 4)) return NO;
    const uint32_t *h = (const uint32_t *)d.bytes;  // [1] phiên bản, [2] số mục, [3] cỡ gốc, [4] cỡ nén
    size_t dau = 20 + size_t(h[2]) * sizeof(MucShader);
    if (h[1] != 1 || d.length != dau + h[4]) return NO;
    gMuc.resize(h[2]);
    memcpy(gMuc.data(), (const uint8_t *)d.bytes + 20, gMuc.size() * sizeof(MucShader));
    NSMutableData *ra = [NSMutableData dataWithLength:h[3]];
    size_t n = compression_decode_buffer((uint8_t *)ra.mutableBytes, h[3], (const uint8_t *)d.bytes + dau, h[4], nullptr,
                                         COMPRESSION_ZLIB);
    if (n != h[3]) return NO;
    gMa = ra;
    return YES;
}

// Một vertex shader phủ kín màn hình, xuất mọi varying mà các shader của game dùng: ghép được với mọi
// pixel shader. Và một pixel shader tối giản để ghép với các vertex shader.
static NSString *const kChung =
    @"#include <metal_stdlib>\nusing namespace metal;\n"
     "struct R { float4 p [[position]];\n"
     "  float4 v0 [[user(locn0)]]; float4 v1 [[user(locn1)]]; float4 v2 [[user(locn2)]]; float4 v3 [[user(locn3)]];\n"
     "  float4 v4 [[user(locn4)]]; float4 v5 [[user(locn5)]]; float4 v6 [[user(locn6)]]; float4 v7 [[user(locn7)]];\n"
     "  float4 v8 [[user(locn8)]]; float4 v9 [[user(locn9)]]; float4 v16 [[user(locn16)]]; float4 v17 [[user(locn17)]];\n"
     "  float4 v30 [[user(locn30)]]; float4 v31 [[user(locn31)]]; };\n"
     "vertex R vs(uint i [[vertex_id]]) {\n"
     "  float2 q = float2((i << 1) & 2, i & 2); R r; r.p = float4(q * 2.0 - 1.0, 0.5, 1.0);\n"
     "  float4 a = float4(q * 4.0, q.yx * 2.0), n = float4(normalize(float3(q - 0.5, 1.0)), 1.0);\n"
     "  r.v0 = a; r.v1 = a.yxwz; r.v2 = n; r.v3 = n.yzxw; r.v4 = n.zxyw; r.v5 = a * 0.5; r.v6 = float4(q * 10.0, 5.0, 1.0);\n"
     "  r.v7 = a * 0.25; r.v8 = n; r.v9 = n; r.v16 = float4(0.8, 0.7, 0.6, 1.0); r.v17 = float4(0.5); r.v30 = a; r.v31 = a;\n"
     "  return r; }\n"
     "fragment float4 ps() { return float4(1.0); }\n";

static MTLCompileOptions *TuyChon(void) {
    MTLCompileOptions *o = [MTLCompileOptions new];
    o.preprocessorMacros = @{@"R_ALPHA_TEST" : @"true"};
    return o;
}

static NSString *TenShader(const MucShader &m) {
    return [NSString stringWithFormat:@"%016llx.%s", m.hash, m.loai ? "ps" : "vs"];
}

static MTLRenderPipelineDescriptor *MoTa(size_t i, id<MTLFunction> f) {
    const MucShader &m = gMuc[i];
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = m.loai ? gVsChung : f;
    d.fragmentFunction = m.loai ? f : gPsChung;
    int mau = m.loai ? m.mauRa : 1;
    for (int k = 0; k < 4; k++)
        if (mau & (1 << k)) d.colorAttachments[k].pixelFormat = MTLPixelFormatBGRA8Unorm;
    if (m.ghiSau) d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
    return d;
}

static void BuocShader(void) {
    if (!NapShader()) {
        Ghi(@"  Bản dựng này không kèm shader của game: bỏ qua.");
        return;
    }
    id<MTLDevice> dev = gDev;
    const size_t n = gMuc.size();
    Ghi([NSString stringWithFormat:@"  %lu shader của game, %.1f MB mã Metal", n, double(gMa.length) / 1e6]);
    NSError *e = nil;
    id<MTLLibrary> ch = [dev newLibraryWithSource:kChung options:nil error:&e];
    gVsChung = [ch newFunctionWithName:@"vs"];
    gPsChung = [ch newFunctionWithName:@"ps"];
    if (!gVsChung || !gPsChung) {
        Ghi([@"  HỎNG shader chung: " stringByAppendingString:e.localizedDescription ?: @"?"]);
        return;
    }
    gHamShader = [NSMutableArray arrayWithCapacity:n];
    for (size_t i = 0; i < n; i++) [gHamShader addObject:NSNull.null];
    __block int hong = 0, xong = 0;
    __block uint64_t tongNs = 0, lonNhat = 0;
    NSMutableArray *ds = [NSMutableArray new];
    dispatch_queue_t khoa = dispatch_queue_create("khoa", DISPATCH_QUEUE_SERIAL);
    dispatch_queue_t hang = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    auto baoLoi = ^(NSString *s) {
        hong++;
        if (ds.count < 40) [ds addObject:s];
        if (ds.count <= 6) Ghi([@"  HỎNG " stringByAppendingString:[s substringToIndex:MIN(s.length, 400u)]]);
    };

    uint64_t t0 = dn_ns();
    dispatch_apply(n, hang, ^(size_t i) {
        @autoreleasepool {
            const MucShader &m = gMuc[i];
            NSString *src = [[NSString alloc] initWithBytes:(const char *)gMa.bytes + m.viTri length:m.dai encoding:NSUTF8StringEncoding];
            uint64_t t = dn_ns();
            NSError *err = nil;
            id<MTLLibrary> lib = [dev newLibraryWithSource:src options:TuyChon() error:&err];
            id<MTLFunction> f = [lib newFunctionWithName:@"main0"];
            t = dn_ns() - t;
            dispatch_sync(khoa, ^{
                tongNs += t;
                lonNhat = MAX(lonNhat, t);
                if (f) gHamShader[i] = f;
                else baoLoi([NSString stringWithFormat:@"%@: %@", TenShader(m), err.localizedDescription]);
                if (++xong % 250 == 0) Ghi([NSString stringWithFormat:@"  … biên dịch %d/%lu", xong, n]);
            });
        }
    });
    double giay = double(dn_ns() - t0) / 1e9;
    Ghi([NSString stringWithFormat:@"  Biên dịch mã nguồn: %d hỏng / %lu, %.1f giây (mỗi shader %.1f ms, lâu nhất %.0f ms)", hong, n, giay,
                                   double(tongNs) / double(n) / 1e6, double(lonNhat) / 1e6]);
    int hongMa = hong;

    hong = xong = 0;
    tongNs = lonNhat = 0;
    t0 = dn_ns();
    dispatch_apply(n, hang, ^(size_t i) {
        @autoreleasepool {
            id f = gHamShader[i];
            if (f == NSNull.null) return;
            uint64_t t = dn_ns();
            NSError *err = nil;
            id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:MoTa(i, f) error:&err];
            t = dn_ns() - t;
            dispatch_sync(khoa, ^{
                tongNs += t;
                lonNhat = MAX(lonNhat, t);
                if (!p) baoLoi([NSString stringWithFormat:@"pipeline %@: %@", TenShader(gMuc[i]), err.localizedDescription]);
                if (++xong % 250 == 0) Ghi([NSString stringWithFormat:@"  … dựng pipeline %d/%lu", xong, n]);
            });
        }
    });
    double giay2 = double(dn_ns() - t0) / 1e9;
    Ghi([NSString stringWithFormat:@"  Dựng pipeline: %d hỏng, %.1f giây (mỗi cái %.1f ms, lâu nhất %.0f ms)", hong, giay2,
                                   double(tongNs) / double(MAX(xong, 1)) / 1e6, double(lonNhat) / 1e6]);
    Ghi(@"  (Mở app lần hai sẽ nhanh hơn vì iOS đã lưu lại: số của lần đầu là số cần xem.)");
    GhiJson(@"shader", @{
        @"so" : @(n), @"hong_ma" : @(hongMa), @"hong_pipeline" : @(hong), @"giay_ma" : @(giay), @"giay_pipeline" : @(giay2), @"loi" : ds
    });
}

static void BuocTocDoGpu(void) {
    if (!gHamShader) {
        Ghi(@"  Không có shader: bỏ qua.");
        return;
    }
    id<MTLDevice> dev = gDev;
    id<MTLCommandQueue> hang = [dev newCommandQueue];
    // Dữ liệu giả: texture nhiễu có mip, thanh ghi hằng số trong [0,1], vòng lặp 4 lần.
    auto taoTex = ^id<MTLTexture>(MTLTextureType kieu, NSUInteger c) {
        MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:c height:c mipmapped:NO];
        t.textureType = kieu;
        if (kieu == MTLTextureType3D) t.depth = c;
        t.mipmapLevelCount = 1;
        t.storageMode = MTLStorageModeShared;
        id<MTLTexture> x = [dev newTextureWithDescriptor:t];
        std::vector<uint32_t> px(c * c);
        uint32_t s = 12345;
        NSUInteger lop = kieu == MTLTextureTypeCube ? 6 : 1, sau = kieu == MTLTextureType3D ? c : 1;
        for (NSUInteger l = 0; l < lop; l++)
            for (NSUInteger z = 0; z < sau; z++) {
                for (auto &v : px) v = (s = s * 1664525 + 1013904223) | 0xFF000000;
                [x replaceRegion:MTLRegionMake3D(0, 0, z, c, c, 1) mipmapLevel:0 slice:l withBytes:px.data() bytesPerRow:c * 4 bytesPerImage:kieu == MTLTextureType3D ? c * c * 4 : 0];
            }
        return x;
    };
    id<MTLTexture> t2 = taoTex(MTLTextureType2D, 512), tc = taoTex(MTLTextureTypeCube, 64), t3 = taoTex(MTLTextureType3D, 16);
    MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
    sd.minFilter = sd.magFilter = MTLSamplerMinMagFilterLinear;
    sd.sAddressMode = sd.tAddressMode = sd.rAddressMode = MTLSamplerAddressModeRepeat;
    id<MTLSamplerState> smp = [dev newSamplerStateWithDescriptor:sd];
    std::vector<float> hs(8192);
    uint32_t s = 99;
    for (auto &f : hs) f = float((s = s * 1664525 + 1013904223) >> 8) / float(1 << 24);
    id<MTLBuffer> bc = [dev newBufferWithBytes:hs.data() length:hs.size() * 4 options:MTLResourceStorageModeShared];
    std::vector<int32_t> hi(1024, 1);
    for (int i = 0; i < 16; i++) hi[i * 4] = 4, hi[i * 4 + 1] = 0, hi[i * 4 + 2] = 1, hi[i * 4 + 3] = 0;
    id<MTLBuffer> bi = [dev newBufferWithBytes:hi.data() length:hi.size() * 4 options:MTLResourceStorageModeShared];
    struct { int32_t alpha[4]; float bias[16]; float vscale[4]; } tt = {{8, 0, 0, 0}, {}, {1, 1, 1, 1}};
    id<MTLBuffer> bs = [dev newBufferWithBytes:&tt length:sizeof tt options:MTLResourceStorageModeShared];

    const NSUInteger W = 1280, H = 720;
    MTLTextureDescriptor *rd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:W height:H mipmapped:NO];
    rd.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    rd.storageMode = MTLStorageModePrivate;
    id<MTLTexture> dich = [dev newTextureWithDescriptor:rd];

    // 24 pixel shader trải đều theo độ dài mã, một màu ra, có đọc texture.
    std::vector<size_t> chon;
    for (size_t i = 0; i < gMuc.size(); i++)
        if (gMuc[i].loai && gMuc[i].mauRa == 1 && !gMuc[i].ghiSau && gMuc[i].sampler && gHamShader[i] != NSNull.null) chon.push_back(i);
    std::sort(chon.begin(), chon.end(), [](size_t a, size_t b) { return gMuc[a].dai < gMuc[b].dai; });
    NSMutableArray *kq = [NSMutableArray new];
    double tong = 0;
    int dem = 0;
    const int kSo = 24;
    for (int k = 0; k < kSo && !chon.empty(); k++) {
        @autoreleasepool {
            size_t i = chon[(chon.size() - 1) * size_t(k) / (kSo - 1)];
            NSError *e = nil;
            MTLRenderPipelineReflection *ref = nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:MoTa(i, gHamShader[i])
                                                                             options:MTLPipelineOptionArgumentInfo
                                                                          reflection:&ref
                                                                               error:&e];
#pragma clang diagnostic pop
            if (!p) continue;
            double nhanh = 1e9;
            for (int lan = 0; lan < 4; lan++) {
                id<MTLCommandBuffer> cb = [hang commandBuffer];
                const int kLuot = 8;  // mỗi lượt một render pass, để GPU không bỏ bớt lớp bị che
                for (int l = 0; l < kLuot; l++) {
                    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
                    rp.colorAttachments[0].texture = dich;
                    rp.colorAttachments[0].loadAction = MTLLoadActionDontCare;
                    rp.colorAttachments[0].storeAction = MTLStoreActionStore;
                    id<MTLRenderCommandEncoder> en = [cb renderCommandEncoderWithDescriptor:rp];
                    [en setRenderPipelineState:p];
                    [en setFragmentBuffer:bc offset:0 atIndex:0];
                    [en setFragmentBuffer:bi offset:0 atIndex:1];
                    [en setFragmentBuffer:bs offset:0 atIndex:2];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
                    for (MTLArgument *a in ref.fragmentArguments) {
                        if (a.type == MTLArgumentTypeTexture)
                            [en setFragmentTexture:a.textureType == MTLTextureTypeCube ? tc : a.textureType == MTLTextureType3D ? t3 : t2
                                           atIndex:a.index];
                        else if (a.type == MTLArgumentTypeSampler)
                            [en setFragmentSamplerState:smp atIndex:a.index];
                    }
#pragma clang diagnostic pop
                    [en drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
                    [en endEncoding];
                }
                [cb commit];
                [cb waitUntilCompleted];
                if (cb.status == MTLCommandBufferStatusCompleted) nhanh = std::min(nhanh, (cb.GPUEndTime - cb.GPUStartTime) * 1000 / kLuot);
                else Ghi([NSString stringWithFormat:@"  GPU báo lỗi ở %@: %@", TenShader(gMuc[i]), cb.error.localizedDescription]);
            }
            if (nhanh > 1e8) continue;  // cả bốn lần đều lỗi, đã ghi ở trên
            tong += nhanh;
            dem++;
            [kq addObject:@{@"shader" : TenShader(gMuc[i]), @"dai" : @(gMuc[i].dai), @"sampler" : @(__builtin_popcount(gMuc[i].sampler)), @"ms_720p" : @(nhanh)}];
            Ghi([NSString stringWithFormat:@"  %@ (%u ký tự, %d texture): %.2f ms phủ kín 1280x720", TenShader(gMuc[i]), gMuc[i].dai,
                                           __builtin_popcount(gMuc[i].sampler), nhanh]);
        }
    }
    if (dem) Ghi([NSString stringWithFormat:@"  Trung bình %.2f ms mỗi lớp phủ kín 720p. Khung 30 FPS có 33 ms.", tong / dem]);

#ifdef CO_METALFX
    if (@available(iOS 16.0, *)) {
        if ([MTLFXSpatialScalerDescriptor supportsDevice:dev]) {
            const NSUInteger RW = 2688, RH = 1512;
            MTLFXSpatialScalerDescriptor *d = [MTLFXSpatialScalerDescriptor new];
            d.inputWidth = W, d.inputHeight = H, d.outputWidth = RW, d.outputHeight = RH;
            d.colorTextureFormat = d.outputTextureFormat = MTLPixelFormatBGRA8Unorm;
            d.colorProcessingMode = MTLFXSpatialScalerColorProcessingModePerceptual;
            id<MTLFXSpatialScaler> fx = [d newSpatialScalerWithDevice:dev];
            MTLTextureDescriptor *od = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:RW height:RH mipmapped:NO];
            od.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
            od.storageMode = MTLStorageModePrivate;
            fx.colorTexture = dich;
            fx.outputTexture = [dev newTextureWithDescriptor:od];
            double nhanh = 1e9;
            for (int lan = 0; lan < 6 && fx; lan++) {
                id<MTLCommandBuffer> cb = [hang commandBuffer];
                [fx encodeToCommandBuffer:cb];
                [cb commit];
                [cb waitUntilCompleted];
                if (cb.status == MTLCommandBufferStatusCompleted) nhanh = std::min(nhanh, (cb.GPUEndTime - cb.GPUStartTime) * 1000);
            }
            if (nhanh < 1e8) {
                Ghi([NSString stringWithFormat:@"  MetalFX 1280x720 -> 2688x1512: %.2f ms", nhanh]);
                GhiJson(@"metalfx_ms", @(nhanh));
            } else {
                Ghi(@"  MetalFX: tạo hoặc chạy không được");
            }
        }
    }
#endif
    GhiJson(@"toc_do_gpu", kq);
}

// Vùng nhớ GPU tính bao nhiêu vào hạn mức RAM của app, ở từng lúc: vừa tạo, CPU ghi, GPU ghi.
static void BuocVungGpu(void) {
    id<MTLCommandQueue> hang = [gDev newCommandQueue];
    NSMutableArray *kq = [NSMutableArray new];
    for (int mb : {128, 192, 512}) {
        @autoreleasepool {
            double d0 = DaDungMB();
            MTLHeapDescriptor *h = [MTLHeapDescriptor new];
            h.storageMode = MTLStorageModeShared;
            const NSUInteger dai = NSUInteger(mb) << 20;
            h.size = [gDev heapBufferSizeAndAlignWithLength:dai options:MTLResourceStorageModeShared].size;
            id<MTLHeap> heap = [gDev newHeapWithDescriptor:h];
            id<MTLBuffer> b = [heap newBufferWithLength:dai options:MTLResourceStorageModeShared];
            if (!b) {
                Ghi([NSString stringWithFormat:@"  Vùng %d MB: KHÔNG tạo được %@", mb, heap ? @"bộ đệm trong vùng" : @"vùng"]);
                continue;
            }
            double d1 = DaDungMB();
            memset(b.contents, 1, b.length / 2);
            double d2 = DaDungMB();
            id<MTLCommandBuffer> cb = [hang commandBuffer];
            id<MTLBlitCommandEncoder> bl = [cb blitCommandEncoder];
            [bl fillBuffer:b range:NSMakeRange(b.length / 2, b.length / 2) value:2];
            [bl endEncoding];
            [cb commit];
            [cb waitUntilCompleted];
            double d3 = DaDungMB();
            Ghi([NSString stringWithFormat:@"  Vùng %d MB: vừa tạo +%.0f, CPU ghi một nửa +%.0f, GPU ghi nửa còn lại +%.0f MB", mb,
                                           d1 - d0, d2 - d0, d3 - d0]);
            [kq addObject:@{@"mb" : @(mb), @"tao" : @(d1 - d0), @"cpu_ghi" : @(d2 - d0), @"gpu_ghi" : @(d3 - d0)}];
        }
    }
    GhiJson(@"vung_gpu", kq);
}

// Thời gian CPU để ghi lệnh vẽ, mỗi lệnh đổi pipeline, hằng số và 4 texture như game làm.
static void BuocLenhVe(void) {
    NSError *e = nil;
    id<MTLLibrary> lib = [gDev newLibraryWithSource:kChung options:nil error:&e];
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [lib newFunctionWithName:@"vs"];
    d.fragmentFunction = [lib newFunctionWithName:@"ps"];
    d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    id<MTLRenderPipelineState> p[2];
    p[0] = [gDev newRenderPipelineStateWithDescriptor:d error:&e];
    d.colorAttachments[0].blendingEnabled = YES;
    p[1] = [gDev newRenderPipelineStateWithDescriptor:d error:&e];
    if (!p[0] || !p[1]) {
        Ghi([@"  HỎNG pipeline: " stringByAppendingString:e.localizedDescription ?: @"?"]);
        return;
    }
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:64 height:64 mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    td.storageMode = MTLStorageModePrivate;
    id<MTLTexture> dich = [gDev newTextureWithDescriptor:td], tex[8];
    for (auto &t : tex) t = [gDev newTextureWithDescriptor:td];
    id<MTLBuffer> hs = [gDev newBufferWithLength:4 << 20 options:MTLResourceStorageModeShared];
    id<MTLCommandQueue> hang = [gDev newCommandQueue];
    NSMutableDictionary *kq = [NSMutableDictionary new];
    for (int so : {500, 1000}) {
        double nhanh = 1e9;
        for (int lan = 0; lan < 10; lan++) {
            @autoreleasepool {
                uint64_t t0 = dn_ns();
                id<MTLCommandBuffer> cb = [hang commandBuffer];
                MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
                rp.colorAttachments[0].texture = dich;
                rp.colorAttachments[0].loadAction = MTLLoadActionClear;
                rp.colorAttachments[0].storeAction = MTLStoreActionStore;
                id<MTLRenderCommandEncoder> en = [cb renderCommandEncoderWithDescriptor:rp];
                [en setVertexBuffer:hs offset:0 atIndex:0];
                [en setFragmentBuffer:hs offset:0 atIndex:0];
                for (int i = 0; i < so; i++) {
                    [en setRenderPipelineState:p[i & 1]];
                    [en setVertexBufferOffset:NSUInteger(i) * 4096 atIndex:0];
                    [en setFragmentBufferOffset:NSUInteger(i) * 4096 atIndex:0];
                    for (int k = 0; k < 4; k++) [en setFragmentTexture:tex[(i + k) & 7] atIndex:NSUInteger(k)];
                    [en drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
                }
                [en endEncoding];
                [cb commit];
                nhanh = std::min(nhanh, double(dn_ns() - t0) / 1e6);
                [cb waitUntilCompleted];
            }
        }
        Ghi([NSString stringWithFormat:@"  %d lệnh vẽ: %.2f ms CPU", so, nhanh]);
        kq[[NSString stringWithFormat:@"%d", so]] = @(nhanh);
    }
    GhiJson(@"lenh_ve_ms", kq);
}

// Lấy mẫu ngoài mép texture: màu viền và gương một lần. Bảng của Apple ghi cần Apple7; A13 là Apple6.
// Để cuối cùng vì có thể làm app dừng, và chính việc đó cũng là câu trả lời.
static void BuocMauVien(void) {
    NSString *ma = @"#include <metal_stdlib>\nusing namespace metal;\n"
                    "kernel void k(texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]], device float4 *r [[buffer(0)]]) {\n"
                    "  r[0] = t.sample(s, float2(1.75, 0.5), level(0)); r[1] = t.sample(s, float2(-0.75, 0.5), level(0));\n"
                    "  r[2] = t.sample(s, float2(-0.25, 0.5), level(0)); }\n";
    NSError *e = nil;
    id<MTLLibrary> lib = [gDev newLibraryWithSource:ma options:nil error:&e];
    id<MTLFunction> f = [lib newFunctionWithName:@"k"];
    id<MTLComputePipelineState> p = f ? [gDev newComputePipelineStateWithFunction:f error:&e] : nil;
    if (!p) {
        Ghi([@"  HỎNG shader đo: " stringByAppendingString:e.localizedDescription ?: @"?"]);
        return;
    }
    // Hai điểm ảnh: trái đỏ, phải xanh lá.
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:2 height:1 mipmapped:NO];
    id<MTLTexture> t = [gDev newTextureWithDescriptor:td];
    const uint32_t px[2] = {0xFF0000FF, 0xFF00FF00};
    [t replaceRegion:MTLRegionMake2D(0, 0, 2, 1) mipmapLevel:0 withBytes:px bytesPerRow:8];
    id<MTLBuffer> r = [gDev newBufferWithLength:48 options:MTLResourceStorageModeShared];
    id<MTLCommandQueue> hang = [gDev newCommandQueue];
    struct Kieu { const char *ten; MTLSamplerAddressMode m; MTLSamplerBorderColor c; float mong[3][4]; };
    static const Kieu ds[] = {
        {"viền trắng", MTLSamplerAddressModeClampToBorderColor, MTLSamplerBorderColorOpaqueWhite, {{1, 1, 1, 1}, {1, 1, 1, 1}, {1, 1, 1, 1}}},
        {"viền đen", MTLSamplerAddressModeClampToBorderColor, MTLSamplerBorderColorOpaqueBlack, {{0, 0, 0, 1}, {0, 0, 0, 1}, {0, 0, 0, 1}}},
        {"viền trong suốt", MTLSamplerAddressModeClampToBorderColor, MTLSamplerBorderColorTransparentBlack, {}},
        {"ngoài mép là 0", MTLSamplerAddressModeClampToZero, MTLSamplerBorderColorTransparentBlack, {{0, 0, 0, 0}, {0, 0, 0, 0}, {0, 0, 0, 0}}},
        {"gương một lần", MTLSamplerAddressModeMirrorClampToEdge, MTLSamplerBorderColorTransparentBlack, {{0, 1, 0, 1}, {0, 1, 0, 1}, {1, 0, 0, 1}}},
    };
    NSMutableDictionary *kq = [NSMutableDictionary new];
    for (auto &k : ds) {
        MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
        sd.sAddressMode = sd.tAddressMode = k.m;
        if (k.m == MTLSamplerAddressModeClampToBorderColor) sd.borderColor = k.c;
        id<MTLSamplerState> sm = [gDev newSamplerStateWithDescriptor:sd];
        BOOL dung = sm != nil;
        float *v = (float *)r.contents;
        std::fill(v, v + 12, -1.0f);  // GPU không ghi thì không được tính là đúng
        if (sm) {
            id<MTLCommandBuffer> cb = [hang commandBuffer];
            id<MTLComputeCommandEncoder> en = [cb computeCommandEncoder];
            [en setComputePipelineState:p];
            [en setTexture:t atIndex:0];
            [en setSamplerState:sm atIndex:0];
            [en setBuffer:r offset:0 atIndex:0];
            [en dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
            [en endEncoding];
            [cb commit];
            [cb waitUntilCompleted];
            dung = cb.status == MTLCommandBufferStatusCompleted;
            for (int i = 0; i < 12; i++) dung &= fabsf(v[i] - k.mong[i / 4][i % 4]) < 0.01f;
        }
        Ghi([NSString stringWithFormat:@"  %@: %@ (ra %.1f %.1f %.1f %.1f)", @(k.ten), dung ? @"đúng" : @"SAI, phải thay", v[0], v[1], v[2], v[3]]);
        kq[@(k.ten)] = @(dung);
    }
    GhiJson(@"mau_vien", kq);
}

// ---------------------------------------------------------------- chạy lần lượt

static void ChayHet(void (^xongHet)(void)) {
    struct Buoc { NSString *ma, *ten; void (*ham)(void); };
    static const Buoc ds[] = {
        {@"may", @"1. Máy và RAM", BuocMay},
        {@"dia_chi", @"2. Không gian địa chỉ (game cần 4 GB liền khối)", BuocDiaChi},
        {@"bat_loi", @"3. Bắt lỗi truy cập bộ nhớ", BuocBatLoi},
        {@"gpu", @"4. GPU", BuocGpu},
        {@"cpu", @"5. Tốc độ CPU (khoảng 15 giây)", BuocCpu},
        {@"shader", @"6. Biên dịch toàn bộ shader của game (có thể mất vài phút)", BuocShader},
        {@"toc_do_gpu", @"7. Tốc độ GPU với shader thật", BuocTocDoGpu},
        {@"vung_gpu", @"8. Vùng nhớ GPU tính vào RAM ra sao", BuocVungGpu},
        {@"lenh_ve", @"9. Thời gian CPU cho lệnh vẽ", BuocLenhVe},
        {@"mau_vien", @"10. Lấy mẫu ngoài mép texture", BuocMauVien},
    };
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    NSString *dang = [u stringForKey:@"dang_chay"];
    NSMutableArray *bo = [([u arrayForKey:@"bo_qua"] ?: @[]) mutableCopy];
    if (dang) {
        Ghi([NSString stringWithFormat:@"!! Lần trước app dừng giữa bước \"%@\": lần này bỏ qua bước đó.", dang]);
        if (![bo containsObject:dang]) [bo addObject:dang];
        [u setObject:bo forKey:@"bo_qua"];
    }
    gDev = MTLCreateSystemDefaultDevice();
    static NSString *const canGpu = @" gpu shader toc_do_gpu vung_gpu lenh_ve mau_vien ";
    for (auto &b : ds) {
        @autoreleasepool {
            Ghi([NSString stringWithFormat:@"\n== %@", b.ten]);
            if ([bo containsObject:b.ma]) {
                Ghi(@"  (bỏ qua: lần trước bước này làm app dừng)");
                continue;
            }
            if (!gDev && [canGpu containsString:[NSString stringWithFormat:@" %@ ", b.ma]]) {
                Ghi(@"  (bỏ qua: máy này không có thiết bị Metal)");
                continue;
            }
            [u setObject:b.ma forKey:@"dang_chay"];
            [u synchronize];
            uint64_t t = dn_ns();
            b.ham();
            Ghi([NSString stringWithFormat:@"  [%.1f giây, đang dùng %.0f MB]", double(dn_ns() - t) / 1e9, DaDungMB()]);
            [u removeObjectForKey:@"dang_chay"];
            [u synchronize];
        }
    }
    Ghi([NSString stringWithFormat:@"\n== XONG. Nhiệt lúc kết thúc: %ld", (long)NSProcessInfo.processInfo.thermalState]);
    dispatch_async(dispatch_get_main_queue(), xongHet);
}

// ---------------------------------------------------------------- giao diện

@interface ManHinh : UIViewController
@end
@implementation ManHinh {
    UITextView *_chu;
    UIButton *_nut;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _chu = [UITextView new];
    _chu.editable = NO;
    _chu.backgroundColor = UIColor.blackColor;
    _chu.textColor = [UIColor colorWithWhite:0.9 alpha:1];
    _chu.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    _nut = [UIButton buttonWithType:UIButtonTypeSystem];
    [_nut setTitle:@"Đang đo, đừng khoá máy…" forState:UIControlStateNormal];
    _nut.enabled = NO;
    [_nut addTarget:self action:@selector(chiaSe) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[ _chu, _nut ]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:v];
    }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_nut.topAnchor constraintEqualToAnchor:g.topAnchor],
        [_nut.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [_nut.heightAnchor constraintEqualToConstant:44],
        [_chu.topAnchor constraintEqualToAnchor:_nut.bottomAnchor],
        [_chu.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_chu.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [_chu.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],
    ]];
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    __weak ManHinh *yeu = self;
    gKhiCoDong = ^{ [yeu capNhat]; };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        ChayHet(^{ [yeu xong]; });
    });
}
- (void)capNhat {
    __block NSString *s;
    dispatch_sync(gHangGhi, ^{ s = [gChu copy]; });
    _chu.text = s;
    [_chu scrollRangeToVisible:NSMakeRange(s.length, 0)];
}
- (void)xong {
    UIApplication.sharedApplication.idleTimerDisabled = NO;
    [_nut setTitle:@"Xong. Bấm để gửi kết quả" forState:UIControlStateNormal];
    _nut.enabled = YES;
}
- (void)chiaSe {
    NSArray *ds = @[ [NSURL fileURLWithPath:TaiLieu(@"do_may.txt")], [NSURL fileURLWithPath:TaiLieu(@"do_may.json")] ];
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:ds applicationActivities:nil];
    a.popoverPresentationController.sourceView = _nut;
    a.popoverPresentationController.sourceRect = _nut.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
@end

@interface CanhApp : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end
@implementation CanhApp
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [ManHinh new];
    [self.window makeKeyAndVisible];
}
@end

@interface AppDo : UIResponder <UIApplicationDelegate>
@end
@implementation AppDo
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        gHangGhi = dispatch_queue_create("ghi", DISPATCH_QUEUE_SERIAL);
        gChu = [NSMutableString new];
        gJson = [NSMutableDictionary new];
        [NSFileManager.defaultManager removeItemAtPath:TaiLieu(@"do_may.txt") error:nil];
        Ghi([NSString stringWithFormat:@"DS Dò Máy %@, %@", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
                                       [NSDate date]]);
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDo.class));
    }
}
