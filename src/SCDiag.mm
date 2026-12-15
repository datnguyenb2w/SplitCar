// NV-20261214-02 (SC-039) giai doan 1: chan doan THU DONG vong doi UIScreen / UIScene / UIWindow.
// Xem SCDiag.h. Vong 2 (sua theo ra soat Codex, PR #5):
//  - Ghi log chan doan qua duong RIENG (loc SC-036 -> NSLog + file), KHONG qua SCLogImpl, nen khong
//    dung chung ngan sach 20 dong/giay va 5000 dong cua SC-029 voi log an toan.
//  - Moi ham public va callback deu co lop chan ngoai le ngoai cung; trang thai duoc don trong @finally.
//  - S1 ghi NGAY khi vao observer (truoc xu ly ket noi/ngat), co moc thoi gian don dieu.
//  - S3 van nhan ra cua so dang teardown (tham chieu yeu rieng).
//  - Cong tac chi nhan Boolean that.
//  - S4: mau chi danh dau "da ghi" khi dong log thuc su duoc ghi; giu moc phat hien, dem thay doi bi mat.
// Khong giu tham chieu manh toi doi tuong UIKit: chi __weak va so con tro (uintptr_t) de so sanh.
#import "common.h"
#import "SCDiag.h"
#import "SCDiagCore.h"
#import "SCRedact.h"

static BOOL gDiagOn = NO;

BOOL SCDiagEnabled(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try {
            NSUserDefaults *p = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
            id v = [p objectForKey:kSCDiagScreenLife];
            // A3: CHI Boolean that (kieu Boolean trong plist). So 1, so 2, 1.0, chuoi, mang -> TAT.
            gDiagOn = v && CFGetTypeID((__bridge CFTypeRef)v) == CFBooleanGetTypeID() && [v boolValue];
        } @catch (NSException *e) { gDiagOn = NO; }
    });
    return gDiagOn;
}

static double SCNow(void) { return [[NSProcessInfo processInfo] systemUptime]; }

#pragma mark - Ghi log rieng (D2, D3; muc 1 Codex)

static SCDiagBudget gBudget;
static BOOL gBudgetReady = NO;
static int gFileRejected = 0; // so dong [diag] khong xep duoc vao hang doi file rieng (van co trong NSLog)

// Tra ve YES neu dong da duoc chap nhan de ghi. Khong bao gio nem ngoai le ra ngoai.
static BOOL SCDiagEmit(double t, NSString *msg)
{
    if (!gDiagOn || ![NSThread isMainThread] || !msg) return NO;
    @try {
        if (!gBudgetReady) { SCDiagBudgetInit(&gBudget); gBudgetReady = YES; }
        SCDiagVerdict v = SCDiagBudgetRequest(&gBudget, t);
        if (v == SCDiagDeny) return NO;
        NSString *line;
        if (v == SCDiagAllowCapNote)
            line = [NSString stringWithFormat:@"[SplitCar] [diag] t=%.3f DAT TRAN %d dong chan doan, ngung ghi chan doan cho lan chay nay", t, SC_DIAG_MAX_LINES];
        else {
            int dropped = SCDiagBudgetTakeDropped(&gBudget);
            NSMutableString *notes = [NSMutableString string];
            if (dropped) [notes appendFormat:@" (truoc do bo %d dong [diag] vi qua %d dong/giay)", dropped, SC_DIAG_MAX_PER_SEC];
            if (gFileRejected) [notes appendFormat:@" (truoc do %d dong [diag] chi co trong log he thong, khong vao file)", gFileRejected];
            gFileRejected = 0;
            line = [NSString stringWithFormat:@"[SplitCar] [diag] t=%.3f %@%@", t, msg, notes];
        }
        NSString *safe = SCRedactString(line); // loc TRUOC khi vao NSLog (D4)
        NSLog(@"%@", safe);
        // Duong file RIENG (hang doi va ngan sach byte tach khoi log an toan). YES = da xep hang,
        // CHUA phai da co trong file; NSLog o tren la kenh da ghi.
        if (!SCFileLogWriteDiag(safe)) gFileRejected++;
        // "Da ghi" o day nghia la: ngan sach chan doan cho phep va da gui NSLog.
        return v == SCDiagAllow;
    } @catch (NSException *e) { return NO; }
}

static BOOL SCDiagLog(double t, NSString *fmt, ...) NS_FORMAT_FUNCTION(2, 3);
static BOOL SCDiagLog(double t, NSString *fmt, ...)
{
    if (!gDiagOn) return NO;
    NSString *msg = nil;
    @try {
        va_list ap;
        va_start(ap, fmt);
        msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
    } @catch (NSException *e) { return NO; }
    return SCDiagEmit(t, msg);
}

#pragma mark - Trang thai phien (chi weak + so)

static __weak UIWindow *gDW = nil;          // cua so dang chan doan
static __weak UIScreen *gDS = nil;          // man hinh xe cua cua so do
static NSUInteger gDWid = 0;                // so cua so dang chan doan (0 = khong co)
static uintptr_t gScenePtr = 0, gScreenPtr = 0; // chi de so sanh, KHONG doc lai thanh doi tuong
static __weak UIWindow *gEndW = nil;        // cua so vua ket thuc chan doan (dang an/go) - muc 3 Codex
static NSUInteger gEndWid = 0;
static uintptr_t gLastScenePtr = 0, gLastScreenPtr = 0; // cua cua so gan nhat (gEndWid)
static dispatch_source_t gTimer = nil;
static SCDiagS4 gS4;

static NSString *SCActName(long a)
{
    switch (a) {
        case UISceneActivationStateUnattached: return @"unattached";
        case UISceneActivationStateForegroundActive: return @"fgActive";
        case UISceneActivationStateForegroundInactive: return @"fgInactive";
        case UISceneActivationStateBackground: return @"background";
        case -7: return @"(khong doc duoc)";
        case -8: return @"(cua so da giai phong)";
        case -9: return @"(khong co windowScene)";
        default: return [NSString stringWithFormat:@"(%ld)", a];
    }
}

// Doc activationState an toan. -7 = ngoai le, -9 = khong co scene.
static long SCDiagAct(UIWindowScene *ws)
{
    if (!ws) return -9;
    @try { return (long)ws.activationState; } @catch (NSException *e) { return -7; }
}

static NSString *SCDiagRole(UIWindowScene *ws)
{
    if (!ws) return @"-";
    @try { NSString *r = ws.session.role; return r ?: @"nil"; } @catch (NSException *e) { return @"(khong doc duoc)"; }
}

static UIWindowScene *SCDiagSceneOf(UIWindow *w)
{
    if (!w) return nil;
    @try { return w.windowScene; } @catch (NSException *e) { return nil; }
}

// C4: kiem tra ton tai VA encoding truoc khi goi getter displayConfiguration (da dung o createWindow).
// -2 = khong goi (khong co doi tuong / method thieu / encoding lech), -1 = goi bi nem ngoai le,
//  0 = doc duoc, gia tri nil, 1 = doc duoc, co gia tri.
static int SCDiagDisplayConfig(UIScreen *s)
{
    if (!s) return -2;
    @try {
        for (NSString *sel in @[@"displayConfiguration", @"_displayConfiguration"])
        {
            if (![s respondsToSelector:NSSelectorFromString(sel)]) continue;
            if (!SCMethodMatches(NSStringFromClass([s class]), sel, NO, @[@"@@:"], NULL)) return -2;
            @try { return objcInvoke(s, sel) ? 1 : 0; }
            @catch (NSException *e) { return -1; }
        }
    } @catch (NSException *e) { return -1; }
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
    if (!gDiagOn) return;
    @try {
        // B1/B2/B3: callback cua phien khac hoac phien da ket thuc thi bo qua.
        if (wid == 0 || wid != gDWid) return;
        @autoreleasepool {
            double t = SCNow();
            UIWindow *w = gDW;
            UIScreen *s = gDS;
            UIWindowScene *ws = SCDiagSceneOf(w);
            // Muc 6 Codex: scene gan muon -> cap nhat so con tro de S2 nhan ra.
            if (ws && gScenePtr == 0)
            {
                gScenePtr = (uintptr_t)(__bridge void *)ws;
                SCDiagLog(t, @"S5b #%lu windowScene xuat hien muon: lop=%@ act=%@ role=%@", (unsigned long)wid,
                          NSStringFromClass([ws class]), SCActName(SCDiagAct(ws)), SCDiagRole(ws));
            }
            SCDiagSample x;
            memset(&x, 0, sizeof x);
            x.inScreens = SCDiagInScreens(s);
            x.act = w ? SCDiagAct(ws) : -8;
            x.dc = SCDiagDisplayConfig(s);
            @try { x.modes = s ? (long)s.availableModes.count : -1; } @catch (NSException *e) { x.modes = -1; }
            if (!SCDiagS4Observe(&gS4, &x, t)) return;
            int lost = gS4.lost;
            // P2 vong 2: khi co thay doi bi mat, KHONG gan mau hien tai cho moc pendingSince.
            NSString *when = lost
                ? [NSString stringWithFormat:@"mau lay luc t=%.3f; tu t=%.3f co %d thay doi khong ghi duoc, khong biet thoi diem rieng cua mau nay", t, gS4.pendingSince, lost]
                : [NSString stringWithFormat:@"doi tu t=%.3f", gS4.pendingSince];
            BOOL ok = SCDiagLog(t, @"S4 #%lu mau: man_hinh_trong_screens=%@ scene=%@ displayConfiguration=%@ modes=%ld (%@)",
                                (unsigned long)wid, SCTriName(x.inScreens), SCActName(x.act), SCDcName(x.dc), x.modes, when);
            SCDiagS4Committed(&gS4, ok, t);
            if (ok) gS4.lost = 0;
        }
    } @catch (NSException *e) {}
}

static void SCDiagStopTimer(void)
{
    @try { if (gTimer) dispatch_source_cancel(gTimer); } @catch (NSException *e) {}
    gTimer = nil;
}

#pragma mark - API

void SCDiagStart(void)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    @try {
        static dispatch_once_t once; // B5: dang ky dung mot lan moi tien trinh SpringBoard
        dispatch_once(&once, ^{
            SCDiagS4Init(&gS4);
            SCDiagLog(SCNow(), @"BAT chan doan vong doi man hinh (NV-02): tran %d dong, toi da %d dong/giay, duong log rieng, chi doc",
                      SC_DIAG_MAX_LINES, SC_DIAG_MAX_PER_SEC);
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
                    double t = NAN;
                    @try {
                        t = SCNow();
                        if (![note.object isKindOfClass:[UIWindowScene class]]) return;
                        UIWindowScene *ws = note.object;
                        UIScreen *scr = nil;
                        @try { scr = ws.screen; } @catch (NSException *e) {}
                        uintptr_t sp = (uintptr_t)(__bridge void *)ws, cp = (uintptr_t)(__bridge void *)scr;
                        // C1 (muc 6 Codex): chi ghi scene lien ket duoc voi man hinh/scene cua SplitCar,
                        // hoac scene khong doc duoc man hinh (ghi "chua xac dinh"). Man hinh khac -> bo qua.
                        NSString *who;
                        if (gDWid && gScenePtr && sp == gScenePtr) who = [NSString stringWithFormat:@"cua so #%lu", (unsigned long)gDWid];
                        else if (gEndWid && gLastScenePtr && sp == gLastScenePtr) who = [NSString stringWithFormat:@"trung so con tro scene cua #%lu (chua xac nhan)", (unsigned long)gEndWid];
                        else who = @"khac";
                        NSString *scrWho;
                        if (!scr) scrWho = @"chua xac dinh";
                        else if (gDWid && cp == gScreenPtr) scrWho = [NSString stringWithFormat:@"man hinh cua #%lu", (unsigned long)gDWid];
                        else if (gEndWid && cp == gLastScreenPtr) scrWho = [NSString stringWithFormat:@"trung so con tro man hinh cua #%lu (chua xac nhan)", (unsigned long)gEndWid];
                        else scrWho = nil;
                        if (!scrWho && [who isEqualToString:@"khac"]) return; // khong lien ket duoc voi xe
                        SCDiagLog(t, @"S2 %@ scene=%@ lop=%@ act=%@ role=%@ man_hinh=%p (%@)", sn, who, NSStringFromClass([ws class]),
                                  SCActName(SCDiagAct(ws)), SCDiagRole(ws), scr, scrWho ?: @"khac");
                    } @catch (NSException *e) { SCDiagLog(t, @"S2 %@ loi doc", sn); }
                }];
            }
            // S3: an/hien cua so dang chan doan HOAC vua ket thuc chan doan (dang teardown).
            for (NSNotificationName n in @[UIWindowDidBecomeHiddenNotification, UIWindowDidBecomeVisibleNotification])
            {
                BOOL hidden = [n isEqualToString:UIWindowDidBecomeHiddenNotification];
                [nc addObserverForName:n object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                    @try {
                        double t = SCNow();
                        UIWindow *w = gDW, *e = gEndW;
                        NSString *tag = nil;
                        if (w && note.object == w && gDWid) tag = [NSString stringWithFormat:@"#%lu", (unsigned long)gDWid];
                        else if (e && note.object == e && gEndWid) tag = [NSString stringWithFormat:@"#%lu (dang teardown/khong cong bo)", (unsigned long)gEndWid];
                        if (!tag) return;
                        SCDiagLog(t, @"S3 cua so %@ %@", tag, hidden ? @"bi AN" : @"HIEN");
                    } @catch (NSException *ex) {}
                }];
            }
        });
    } @catch (NSException *e) {}
}

// Goi NGAY khi vao observer ket noi/ngat, TRUOC khi SplitCar xu ly (muc 3 Codex): moc t va so cua so
// dang chan doan la trang thai truoc xu ly.
void SCDiagScreenNote(const char *kind, id object)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    @try {
        double t = SCNow();
        UIScreen *s = [object isKindOfClass:[UIScreen class]] ? object : nil;
        uintptr_t p = (uintptr_t)(__bridge void *)s;
        NSString *who = !s ? @"khong phai UIScreen" :
            (gDWid && p == gScreenPtr ? [NSString stringWithFormat:@"man hinh cua #%lu", (unsigned long)gDWid] :
             (gEndWid && p == gLastScreenPtr ? [NSString stringWithFormat:@"trung so con tro man hinh cua #%lu (chua xac nhan)", (unsigned long)gEndWid] : @"khac"));
        SCDiagLog(t, @"S1 %s (truoc xu ly) man_hinh=%p (%@) trong_screens=%@ cua_so_dang_chan_doan=#%lu cua_so_gan_nhat_da_ket_thuc=#%lu",
                  kind, s, who, SCTriName(SCDiagInScreens(s)), (unsigned long)gDWid, (unsigned long)gEndWid);
    } @catch (NSException *e) {}
}

void SCDiagWindowBegan(UIWindow *window, UIScreen *screen, NSUInteger wid)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread] || !window || !wid) return;
    @try {
        double t = SCNow();
        SCDiagStopTimer(); // phong truong hop phien truoc chua ket thuc
        gDW = window; gDS = screen; gDWid = wid;
        SCDiagS4NewWindow(&gS4); // giu moc ghi cuoi: 1 dong S4/giay xuyen cua so
        UIWindowScene *ws = SCDiagSceneOf(window);
        gScenePtr = (uintptr_t)(__bridge void *)ws;
        gScreenPtr = (uintptr_t)(__bridge void *)screen;
        SCDiagLog(t, @"S5 #%lu tao: lop_cua_so=%@ windowScene=%@ lop_scene=%@ act=%@ role=%@ man_hinh=%p displayConfiguration=%@",
                  (unsigned long)wid, NSStringFromClass([window class]), ws ? @"co" : @"KHONG", ws ? NSStringFromClass([ws class]) : @"-",
                  ws ? SCActName(SCDiagAct(ws)) : @"-", SCDiagRole(ws), screen, SCDcName(SCDiagDisplayConfig(screen)));

        // S4: timer chi mang theo so wid, khong mang doi tuong.
        dispatch_source_t tm = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        if (!tm) { SCDiagLog(t, @"S4 #%lu khong tao duoc timer", (unsigned long)wid); return; }
        dispatch_source_set_timer(tm, dispatch_time(DISPATCH_TIME_NOW, 0), NSEC_PER_SEC, NSEC_PER_SEC / 10);
        NSUInteger capturedWid = wid;
        dispatch_source_set_event_handler(tm, ^{ SCDiagSampleTick(capturedWid); });
        gTimer = tm;
        dispatch_resume(tm);
    } @catch (NSException *e) {}
}

void SCDiagWindowEnded(NSUInteger wid, const char *why)
{
    if (!SCDiagEnabled() || ![NSThread isMainThread]) return;
    if (!wid || wid != gDWid) return; // goi lap lai hoac cua so khac: bo qua
    @try {
        double t = SCNow();
        SCDiagStopTimer();
        SCDiagLog(t, @"#%lu ket thuc chan doan (%s)", (unsigned long)wid, why ?: "?");
    } @catch (NSException *e) {}
    @finally {
        // Don trang thai trong moi truong hop, ke ca khi ghi log loi. Giu tham chieu YEU toi cua so
        // dang an/go de S3 van nhan ra (muc 3 Codex).
        gTimer = nil;
        gEndW = gDW; gEndWid = wid; gLastScenePtr = gScenePtr; gLastScreenPtr = gScreenPtr;
        gDW = nil; gDS = nil; gDWid = 0; gScenePtr = 0; gScreenPtr = 0;
    }
}
