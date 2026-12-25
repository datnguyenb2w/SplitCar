// SplitCar - chia doi man hinh CarPlay.
// Phan "host app len man hinh CarPlay" duoc phat trien tu du an ma nguon mo
// carplay-cast (CarPlayEnable) cua Ethan Arbuckle, giay phep Apache 2.0.
#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

// SC-029: log co gioi han tan suat (toi da ~20 dong/giay, phan vuot duoc dem va bao lai)
void SCLogImpl(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
#define SCLog(fmt, ...) SCLogImpl(@"[SplitCar] " fmt, ##__VA_ARGS__)

#define getIvar(object, ivar) [object valueForKey:ivar]
#define setIvar(object, ivar, value) [object setValue:value forKey:ivar]

// Goi ham TRA VE OBJECT
#define objcInvokeT(a, b, t) ((t (*)(id, SEL))objc_msgSend)(a, NSSelectorFromString(b))
#define objcInvoke(a, b) objcInvokeT(a, b, id)
#define objcInvoke_1(a, b, c) ((id (*)(id, SEL, typeof(c)))objc_msgSend)(a, NSSelectorFromString(b), c)
#define objcInvoke_2(a, b, c, d) ((id (*)(id, SEL, typeof(c), typeof(d)))objc_msgSend)(a, NSSelectorFromString(b), c, d)
#define objcInvoke_3(a, b, c, d, e) ((id (*)(id, SEL, typeof(c), typeof(d), typeof(e)))objc_msgSend)(a, NSSelectorFromString(b), c, d, e)
// SC-025: goi ham TRA VE VOID. Khong dung objcInvoke cho ham void: ARC se coi rac trong x0 la object.
#define objcInvokeV(a, b) ((void (*)(id, SEL))objc_msgSend)(a, NSSelectorFromString(b))
#define objcInvokeV_1(a, b, c) ((void (*)(id, SEL, typeof(c)))objc_msgSend)(a, NSSelectorFromString(b), c)

// Nem exception neu API rieng tra ve sai -> bat lai va hien loi len man hinh xe de de bao loi
#define SCExpect(obj, type) \
    if (!(obj) || ![(obj) isKindOfClass:NSClassFromString(type)]) \
        [NSException raise:@"SplitCarUnexpectedObject" format:@"Can %@ nhung nhan %@ (%s:%d)", type, obj, __FILE__, __LINE__]

// Thong bao gui sang process cua app de ep huong xoay
#define SC_ORIENTATION_NOTIFICATION @"vn.splitcar.orientation"
// SpringBoard vua khoi dong: moi app bo ep huong xoay (SC-011)
#define SC_RESET_NOTIFICATION @"vn.splitcar.reset"

// Luu cai dat (trong SpringBoard)
#define SC_PREFS_SUITE @"vn.splitcar"
#define kSCLeftApp   @"leftApp"
#define kSCRightApp  @"rightApp"
#define kSCRatio     @"ratio"      // 0 = 50/50, 1 = 60/40, 2 = 40/60
#define kSCFitMode   @"fitMode"    // YES = vua khung (app tu dan trang), NO = keo gian

#define SC_DOCK_WIDTH 56.0

// Bundle ID cua cac app dang duoc host tren CarPlay (khong cho vao nen / khoa)
NSMutableSet *SCHostedBundleIDs(void);

// Cong tac bat/tat tung hook (sua bang Filza; may Dopamine cua anh Dat: /var/jb/var/mobile/Library/Preferences/vn.splitcar.plist)
#define kSCHookKeepAlive     @"hookKeepAlive"      // giu app tren xe chay khi khoa may / mo app khac (mac dinh BAT)
#define kSCHookRotationGuard @"hookRotationGuard"  // chong crash khi iPhone nam ngua (mac dinh BAT)
#define kSCHookPlaceholder   @"hookPlaceholder"    // chu "Dang chay tren man hinh xe" tren iPhone (mac dinh BAT)
#define kSCHookCallMinimize  @"hookCallMinimize"   // tu thu nho khi co cuoc goi (mac dinh BAT) (SC-016)
#define kSCFileLog           @"fileLog"            // SC-036: ghi log ra file (mac dinh BAT trong giai doan kiem thu)
#define kSCDiagDryRun        @"diagDryRun"         // SC-038: do kho dinh danh scene khi cham bong bong bi khoa (mac dinh BAT, chi doc)
#define kSCTrialSplit        @"trialSplit"         // NV-04: che do thu chia doi. MAC DINH TAT; chi Boolean YES moi bat; tu ve NO sau 1 phien loi
#define kSCSafeMode          @"safeMode"           // tu bat khi crash lien tiep; SplitCar khong hook gi trong SpringBoard. Dat NO de bat lai

BOOL SCHookEnabled(NSString *key);

// SC-036: ghi log ra file (chi SpringBoard goi SCFileLogStart; o process khac SCFileLogWrite khong lam gi)
void SCFileLogStart(void);
void SCFileLogWrite(NSString *line);
void SCFileLogFlush(int ms);        // NV-04: cho ghi xong, co gioi han thoi gian
BOOL SCFileLogWriteDiag(NSString *line); // NV-02: hang doi + ngan sach byte rieng cho [diag]
BOOL SCSafeMode(void);
BOOL SCTrialSplitEnabled(void); // NV-04: doc mot lan moi lan SpringBoard khoi dong
// NV-04: chi doc. PID cua app dang chay (0 = khong chay HOAC khong doc duoc)
long long SCRunningPidOfApp(id app);
// NV-04: danh tinh scene mac dinh cua app (createPrimaryIfRequired:NO). Moi sai lech -> nil + ly do.
id SCTrialSceneIdentity(id manager, id app, NSString *bundleID, NSString **why);
// NV-04: handle co dung la cua app nay khong (doc handle.application.bundleIdentifier)
BOOL SCTrialHandleMatches(id handle, NSString *bundleID);

// SC-026: danh dau phien chia doi (de phat hien phien ket thuc bat thuong)
void SCSessionBegan(void);
void SCSessionEnded(void);

// SC-025: tu kiem tra API rieng khi khoi dong
NSString *SCNormalizeEncoding(const char *enc);
BOOL SCMethodMatches(NSString *className, NSString *selName, BOOL classMethod, NSArray<NSString *> *expected, NSString **actualOut);
// Tra ve nil neu moi API loi deu khop; nguoc lai tra ve mo ta API thieu/lech
NSString *SCCoreAPIProblem(void);    // API host app
NSString *SCWindowAPIProblem(void);  // API tao cua so tren xe (SC-032)
UIImage *SCIconForBundle(NSString *bundleID); // SC-031
void SCRunSelfCheck(void);
void SCSceneIdentityDryRun(void);     // SC-038 buoc 1: chi doc, ghi log, khong mo khoa
