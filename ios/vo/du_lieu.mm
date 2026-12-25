#import "du_lieu.h"

NSString* TimGame(NSString* goc, int sau) {
  NSFileManager* fm = NSFileManager.defaultManager;
  if ([fm fileExistsAtPath:[goc stringByAppendingPathComponent:@"DARKSOULS.exe"]]) return goc;
  if (sau == 0) return nil;
  for (NSString* t in [fm contentsOfDirectoryAtPath:goc error:nil]) {
    NSString* p = [goc stringByAppendingPathComponent:t];
    BOOL la_thu_muc = NO;
    if ([fm fileExistsAtPath:p isDirectory:&la_thu_muc] && la_thu_muc)
      if (NSString* r = TimGame(p, sau - 1)) return r;
  }
  return nil;
}

NSArray<NSString*>* FileThua(NSString* cu, NSString* moi, unsigned long long* byte) {
  NSFileManager* fm = NSFileManager.defaultManager;
  NSMutableArray<NSString*>* ds = [NSMutableArray array];
  *byte = 0;
  if ([cu.stringByResolvingSymlinksInPath isEqualToString:moi.stringByResolvingSymlinksInPath]) return ds;
  for (NSString* t in [fm subpathsOfDirectoryAtPath:moi error:nil]) {
    NSDictionary* a = [fm attributesOfItemAtPath:[moi stringByAppendingPathComponent:t] error:nil];
    NSDictionary* b = [fm attributesOfItemAtPath:[cu stringByAppendingPathComponent:t] error:nil];
    if (![a.fileType isEqualToString:NSFileTypeRegular] || ![b.fileType isEqualToString:NSFileTypeRegular]) continue;
    if (a.fileSize != b.fileSize) continue;
    [ds addObject:t];
    *byte += b.fileSize;
  }
  return ds;
}

int XoaFile(NSString* cu, NSArray<NSString*>* ds) {
  int n = 0;
  for (NSString* t in ds) n += [NSFileManager.defaultManager removeItemAtPath:[cu stringByAppendingPathComponent:t] error:nil];
  return n;
}
