// NV-20261214-02 (SC-039) giai doan 1: chan doan THU DONG vong doi UIScreen / UIScene / UIWindow.
// Xem SCDiag.h. Moi ham deu thoat ngay khi cong tac TAT (mac dinh) hoac khi khong o main thread.
// Khong giu tham chieu manh toi doi tuong UIKit: chi __weak va so con tro (uintptr_t) de so sanh.
#import "common.h"
#import "SCDiag.h"

static BOOL gDiagOn = NO;

BOOL SCDiagEnabled(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try {
            NSUserDefaults *p = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
            id v = [p objectForKey:kSCDiagScreenLife];
            // A3: chi chap nhan kieu so/Boolean. Chuoi, mang, du lieu hong -> TAT.
            gDiagOn = [v isKindOfClass:[NSNumber class]] && [v boolValue];
        } @catch (NSException *e) { gDiagOn = NO; }
    });
    return gDiagOn;
}

#pragma mark - Log co tran (D2, D3)

static const int kDiagMaxLines = 200;   // tran moi lan chay SpringBoard (gom dong bao dat tran)
static const int kDiagMaxPerSec = 5;    // de chua cho log an toan trong gioi han 20 dong/giay cua SC-029
static int gDiagLines = 0;
static long gDiagSecond = -1;
static int gDiagInSecond = 0;
static int gDiagDropped = 0;

static void SCDiagLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
static void SCDiagLog(NSString *fmt, ...)
{
    if (!gDiagOn || ![NSThread isMainThread]) return;
    if (gDiagLines >= kDiagMaxLines) return;
    double t = [[NSProcessInfo processInfo] systemUptime];
    long sec = (long)t;
    if (sec != gDiagSecond) { gDiagSecond = sec; gDiagInSecond = 0; }
    if (gDiagInSecond >= kDiagMaxPerSec) { gDiagDropped++; return; }
    gDiagInSecond++;
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    gDiagLines++;
    NSString *drop = gDiagDropped ? [NSString stringWithFormat:@" (bo %d dong vi qua %d dong/giay)", gDiagDropped, kDiagMaxPerSec] : @"";
    gDiagDropped = 0;
    if (gDiagLines >= kDiagMaxLines)
        SCLog(@"[diag] t=%.3f DAT TRAN %d dong chan doan, ngung ghi chan doan cho lan chay nay", t, kDiagMaxLines);
    else
        SCLog(@"[diag] t=%.3f %@%@", t, msg, drop);
}

#pragma mark - Trang thai phien (chi weak + so)

static __weak UIWindow *gDW = nil;          // cua so dang chan doan
static __weak UIScreen *gDS = nil;          // man hinh xe cua cua so do
static NSUInteger gDWid = 0;                // so cua so dang chan doan (0 = khong co)
static uintptr_t gScenePtr = 0, gScreenPtr = 0; // chi de so sanh, KHONG doc lai thanh doi tuong
static NSUInteger gLastWid = 0;             // cua so gan nhat (de gan nhan S2 den sau teardown, C3)
static uintptr_t gLastScenePtr = 0, gLastScreenPtr = 0;
static dispatch_source_t gTimer = nil;

typedef struct { int inScreens; long act; int dc; long modes; } SCDiagSample;
static SCDiagSample gLast;
static BOOL gHaveLast = NO;

static NSString *SCActName(long a)
{
    switch (a) {
        case UISceneActivationStateUnattached: return @"unattached";
        case UISceneActivationStateForegroundActive: return @"fgActive";
        case UISceneActivationStateForegroundInactive: return @"fgInactive";
        case UISceneActivationStateBackground: return @"background";
        case -8: return @"(cua so da giai phong)";
        case -9: return @"(khong co windowScene)";
        default: return [NSString stringWithFormat:@"(%ld)", a];
    }
}

// C4: kiem tra ton tai VA encoding truoc khi goi getter displayConfiguration (da dung o createWindow).
// -2 = khong goi (khong co doi tuong / method thieu / encoding lech), -1 = goi bi nem ngoai le,
//  0 = doc duoc, gia tri nil, 1 = doc duoc, co gia tri.
static int SCDiagDisplayConfig(UIScreen *s)
{
    if (!s) return -2;
    for (NSString *sel in @[@"displayConfiguration", @"_displayConfiguration"])
    {
        if (![s respondsToSelector:NSSelectorFromString(sel)]) continue;
        if (!SCMethodMatches(NSStringFromClass([s class]), sel, NO, @[@"@@:"], NULL)) return -2;
        @try { return objcInvoke(s, sel) ? 1 : 0; }
        @catch (NSException *e) { return -1; }
    }
    return -2;
}

static NSString *SCDcName(int v)
{
    switch (v) { case 1: return @"co"; case 0: return @"nil"; case -1: return @"ngoai_le"; default: return @"khong_doc"; }
}

static int SCDiagInScreens(UIScreen *s)
{
    if (!s) return -1;
    @try { return [[UIScreen screens] containsObject:s] ? 1 : 0; } @catch (NSException *e) { return -1; }
}

static NSString *SCTriName(int v) { return v == 1 ? @"co" : (v == 0 ? @"KHONG" : @"?"); }

#pragma mark - S4: lay mau 1 Hz, chi ghi khi doi

static void SCDiagSampleTick(NSUInteger wid)
{
    // B1/B2/B3: callback cua phien khac hoac phien da ket thuc thi bo qua.
    if (!gDiagOn || wid == 0 || wid != gDWid) return;
    @autoreleasepool {
        UIWindow *w = gDW;
        UIScreen *s = gDS;
        SCDiagSample x;
        memset(&x, 0, sizeof x); // padding cung bang 0 de memcmp dung (D1)
        x.inScreens = SCDiagInScreens(s);
        if (!w) x.act = -8;
        else {
            UIWindowScene *ws = nil;
            @try { ws = w.windowScene; } @catch (NSException *e) {}
            x.act = ws ? (long)ws.activationState : -9;
        }
        x.dc = SCDiagDisplayConfig(s);
        @try { x.modes = s ? (long)s.availableModes.count : -1; } @catch (NSException *e) { x.modes = -1; }
        if (gHaveLast && memcmp(&x, &gLast, sizeof x) == 0) return; // D1: khong lap mau khong doi
        gLast = x; gHaveLast = YES;
        SCDiagLog(@"S4 #%lu mau: man_hinh_trong_screens=%@ scene=%@ displayConfiguration=%@ modes=%ld",
                  (unsigned long)wid, SCTriName(x.inScreens), SCActName(x.act), SCDcName(x.dc), x.modes);
    }
}

static void SCDiagStopTimer(void)
{
    if (gTimer) { dispatch_source_cancel(gTimer); gTimer = nil; }
}

#pragma mark - API

void SCDiagStart(void)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    static dispatch_once_t once; // B5: dang ky dung mot lan moi tien trinh SpringBoard
    dispatch_once(&once, ^{
        memset(&gLast, 0, sizeof gLast);
        SCDiagLog(@"BAT chan doan vong doi man hinh (NV-02): tran %d dong, toi da %d dong/giay, chi doc", kDiagMaxLines, kDiagMaxPerSec);
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        // S2: thong bao cong khai cua UIScene. Block khong giu doi tuong nao.
        NSArray<NSNotificationName> *names = @[UISceneWillConnectNotification, UISceneWillEnterForegroundNotification,
            UISceneDidActivateNotification, UISceneWillDeactivateNotification,
            UISceneDidEnterBackgroundNotification, UISceneDidDisconnectNotification];
        NSArray<NSString *> *shortNames = @[@"willConnect", @"willEnterFg", @"didActivate", @"willDeactivate", @"didEnterBg", @"didDisconnect"];
        for (NSUInteger i = 0; i < names.count; i++)
        {
            NSString *sn = shortNames[i];
            [nc addObserverForName:names[i] object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                @try {
                    if (![note.object isKindOfClass:[UIWindowScene class]]) return;
                    UIWindowScene *ws = note.object;
                    UIScreen *scr = ws.screen;
                    if (scr == [UIScreen mainScreen]) return; // C1: scene tren iPhone khong lien quan
                    uintptr_t sp = (uintptr_t)(__bridge void *)ws, cp = (uintptr_t)(__bridge void *)scr;
                    NSString *who;
                    if (gDWid && sp == gScenePtr) who = [NSString stringWithFormat:@"cua so #%lu", (unsigned long)gDWid];
                    else if (gLastWid && sp == gLastScenePtr) who = [NSString stringWithFormat:@"co the cua so cu #%lu (trung so con tro)", (unsigned long)gLastWid];
                    else who = @"khac";
                    NSString *scrWho = !scr ? @"nil" : (cp == gScreenPtr && gDWid ? @"man hinh dang gan" :
                                                       (cp == gLastScreenPtr ? @"man hinh cua cua so cu" : @"khac"));
                    NSString *role = nil;
                    @try { role = ws.session.role; } @catch (NSException *e) {}
                    SCDiagLog(@"S2 %@ scene %@ lop=%@ act=%@ role=%@ man_hinh=%p (%@)", sn, who, NSStringFromClass([ws class]),
                              SCActName((long)ws.activationState), role ?: @"?", scr, scrWho);
                } @catch (NSException *e) { SCDiagLog(@"S2 %@ loi doc: %@", sn, e.name); }
            }];
        }
        // S3: an/hien cua so SplitCar dang chan doan.
        for (NSNotificationName n in @[UIWindowDidBecomeHiddenNotification, UIWindowDidBecomeVisibleNotification])
        {
            BOOL hidden = [n isEqualToString:UIWindowDidBecomeHiddenNotification];
            [nc addObserverForName:n object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                UIWindow *w = gDW;
                if (!w || note.object != w || !gDWid) return;
                SCDiagLog(@"S3 cua so #%lu %@", (unsigned long)gDWid, hidden ? @"bi AN" : @"HIEN");
            }];
        }
    });
}

void SCDiagScreenNote(const char *kind, id object)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    @try {
        UIScreen *s = [object isKindOfClass:[UIScreen class]] ? object : nil;
        uintptr_t p = (uintptr_t)(__bridge void *)s;
        NSString *who = !s ? @"khong phai UIScreen" : (gDWid && p == gScreenPtr ? @"man hinh cua cua so dang chan doan" :
                                                     (p == gLastScreenPtr ? @"man hinh cua cua so cu" : @"khac"));
        SCDiagLog(@"S1 %s man_hinh=%p (%@) trong_screens=%@ cua_so_dang_chan_doan=#%lu", kind, s, who,
                  SCTriName(SCDiagInScreens(s)), (unsigned long)gDWid);
    } @catch (NSException *e) {}
}

void SCDiagWindowBegan(UIWindow *window, UIScreen *screen, NSUInteger wid)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread] || !window || !wid) return;
    SCDiagStopTimer(); // phong truong hop phien truoc chua ket thuc
    gDW = window; gDS = screen; gDWid = wid; gHaveLast = NO;
    UIWindowScene *ws = nil;
    @try { ws = window.windowScene; } @catch (NSException *e) {}
    gScenePtr = (uintptr_t)(__bridge void *)ws;
    gScreenPtr = (uintptr_t)(__bridge void *)screen;
    NSString *role = nil;
    @try { role = ws.session.role; } @catch (NSException *e) {}
    SCDiagLog(@"S5 #%lu tao: lop_cua_so=%@ windowScene=%@ lop_scene=%@ act=%@ role=%@ man_hinh=%p displayConfiguration=%@",
              (unsigned long)wid, NSStringFromClass([window class]), ws ? @"co" : @"KHONG", ws ? NSStringFromClass([ws class]) : @"-",
              ws ? SCActName((long)ws.activationState) : @"-", role ?: @"?", screen, SCDcName(SCDiagDisplayConfig(screen)));

    // S4: timer chi mang theo so wid, khong mang doi tuong.
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    if (!t) { SCDiagLog(@"S4 #%lu khong tao duoc timer", (unsigned long)wid); return; }
    dispatch_source_set_timer(t, dispatch_time(DISPATCH_TIME_NOW, 0), NSEC_PER_SEC, NSEC_PER_SEC / 10);
    NSUInteger capturedWid = wid;
    dispatch_source_set_event_handler(t, ^{ SCDiagSampleTick(capturedWid); });
    gTimer = t;
    dispatch_resume(t);
}

void SCDiagWindowEnded(NSUInteger wid, const char *why)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    if (!wid || wid != gDWid) return; // goi lap lai hoac cua so khac: bo qua
    SCDiagStopTimer();
    SCDiagLog(@"#%lu ket thuc chan doan (%s)", (unsigned long)wid, why ?: "?");
    gLastWid = wid; gLastScenePtr = gScenePtr; gLastScreenPtr = gScreenPtr;
    gDW = nil; gDS = nil; gDWid = 0; gScenePtr = 0; gScreenPtr = 0; gHaveLast = NO;
}
