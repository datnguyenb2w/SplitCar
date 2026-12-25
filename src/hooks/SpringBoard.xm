#import "../common.h"
#import "../SCSplitWindow.h"
#import "../SCDiag.h"


NSMutableSet *SCHostedBundleIDs(void)
{
    static NSMutableSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = [NSMutableSet set]; });
    return set;
}

// ---------------------------------------------------------------- Cai dat / che do an toan
static NSUserDefaults *SCPrefs(void)
{
    static NSUserDefaults *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE]; });
    return d;
}

BOOL SCSafeMode(void)
{
    return [SCPrefs() boolForKey:kSCSafeMode];
}

BOOL SCHookEnabled(NSString *key)
{
    if (SCSafeMode()) return NO;
    id v = [SCPrefs() objectForKey:key];
    if (v) return [v boolValue];
    return YES; // mac dinh: tat ca BAT
}

BOOL SCTrialSplitEnabled(void)
{
    static BOOL on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id v = SCSafeMode() ? nil : [SCPrefs() objectForKey:kSCTrialSplit];
        on = v && CFGetTypeID((__bridge CFTypeRef)v) == CFBooleanGetTypeID() && [v boolValue]; // chi Boolean that
    });
    return on;
}

// SC-006: Dem so lan SpringBoard chet trong vong 30 giay sau khi khoi dong.
// 3 lan lien tiep -> tu bat che do an toan. iOS khong cho biet respring la do nguoi dung hay do crash,
// nen respring tay 3 lan lien trong 30 giay cung bi tinh.
static void SCCrashGuard(void)
{
    NSUserDefaults *p = SCPrefs();
    NSInteger boots = [p integerForKey:@"unstableBoots"] + 1;
    [p setInteger:boots forKey:@"unstableBoots"];
    [p synchronize];
    if (boots >= 3 && !SCSafeMode())
    {
        SCLog(@"SpringBoard khoi dong loi %ld lan lien tiep -> bat che do an toan", (long)boots);
        [p setBool:YES forKey:kSCSafeMode];
        [p synchronize];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SCLog(@"SpringBoard on dinh 30 giay -> dat lai bo dem");
        [SCPrefs() setInteger:0 forKey:@"unstableBoots"];
        [SCPrefs() synchronize];
    });
}

// SC-026: co "phien chia doi dang mo". Neu SpringBoard khoi dong ma co van bat
// -> phien truoc ket thuc bat thuong (crash/respring khi dang chia doi).
void SCSessionBegan(void)
{
    [SCPrefs() setBool:YES forKey:@"sessionActive"];
    [SCPrefs() synchronize];
}

void SCSessionEnded(void)
{
    [SCPrefs() setBool:NO forKey:@"sessionActive"];
    [SCPrefs() setInteger:0 forKey:@"abnormalSessions"];
    [SCPrefs() synchronize];
}

static void SCCheckPreviousSession(void)
{
    NSUserDefaults *p = SCPrefs();
    if (![p boolForKey:@"sessionActive"]) return;
    NSInteger n = [p integerForKey:@"abnormalSessions"] + 1;
    [p setInteger:n forKey:@"abnormalSessions"];
    [p setBool:NO forKey:@"sessionActive"];
    SCLog(@"Phien chia doi truoc ket thuc bat thuong (lan %ld lien tiep)", (long)n);
    // NV-04: MOT phien loi la tu tat che do thu (truoc khi SCTrialSplitEnabled duoc doc lan dau)
    if ([p objectForKey:kSCTrialSplit])
    {
        [p setBool:NO forKey:kSCTrialSplit];
        SCLog(@"-> tu TAT che do thu chia doi (trialSplit = NO)");
    }
    if (n >= 2 && !SCSafeMode())
    {
        SCLog(@"2 phien chia doi lien tiep ket thuc bat thuong -> bat che do an toan");
        [p setBool:YES forKey:kSCSafeMode];
    }
    [p synchronize];
}

// SC-003/SC-021/SC-025: chi hook khi class, method VA toan bo chu ky (kieu tra ve + tham so) khop.
static BOOL SCCanHook(NSString *className, NSString *selName, NSArray<NSString *> *expected)
{
    NSString *actual = nil;
    if (SCMethodMatches(className, selName, NO, expected, &actual))
    {
        SCLog(@"Hook %@ %@ [%@]", className, selName, actual);
        return YES;
    }
    SCLog(@"BO QUA hook %@ %@: chu ky %@ khong khop %@", className, selName, actual, [expected componentsJoinedByString:@" | "]);
    return NO;
}

static NSString *SCBundleIDForScene(id scene)
{
    @try
    {
        // NV-04: iOS 16.7.10 co -[FBScene clientProcess] (da do); `client` chi la duong cu
        if ([scene respondsToSelector:NSSelectorFromString(@"clientProcess")])
        {
            id cp = objcInvoke(scene, @"clientProcess");
            return [cp respondsToSelector:@selector(bundleIdentifier)] ? objcInvoke(cp, @"bundleIdentifier") : nil;
        }
        id client = objcInvoke(scene, @"client");
        if ([client respondsToSelector:NSSelectorFromString(@"process")])
            return objcInvoke(objcInvoke(client, @"process"), @"bundleIdentifier");
    }
    @catch (NSException *e) {}
    return nil;
}

// SC-039 (0.2.5-7.2): logic quyet dinh ket noi / ngat nam trong src/SCConnLogic.c (C thuan) va duoc
// kiem bang tests/conn_model.c trong CI. Phan duoi day chi la "the gioi" UIKit cho logic do:
// quan sat danh sach man hinh, phan loai 3 trang thai, hen gio, va thuc hien hanh dong.
// - Hai bo dem rieng (ket noi / ngat): thong bao ngat KHONG bao gio huy lich ket noi (Codex 02 A).
// - So con tro truoc moi truy van; chan doan ghi SAU hanh dong, trong @try rieng (Codex 02 C).
static SCConn gConn;

static int SCWIsListed(void *ctx, SCScreenRef s)
{
    if (!s) return 0;
    for (UIScreen *x in [UIScreen screens]) if ((__bridge const void *)x == s) return 1; // chi so con tro
    return 0;
}
static SCTri SCWIsCar(void *ctx, SCScreenRef s) { return s ? SCCarScreenTri((__bridge UIScreen *)s) : SCTriUnknown; }
static int SCWIsDead(void *ctx, SCScreenRef s) { return s && SCIsDeadScreen((__bridge UIScreen *)s); }
static int SCWList(void *ctx, SCScreenRef *out, int max)
{
    int n = 0;
    for (UIScreen *x in [UIScreen screens]) { if (n >= max) break; out[n++] = (__bridge const void *)x; }
    return n;
}
static SCScreenRef SCWAttached(void *ctx) { return (__bridge const void *)[SCSplitWindow attachedCarScreen]; }
static unsigned SCWSession(void *ctx) { return (unsigned)[SCSplitWindow attachedSessionID]; }
static int SCWShown(void *ctx) { return [SCSplitWindow attachedShown] ? 1 : 0; }
static void SCWMark(void *ctx, SCScreenRef s) { SCMarkScreenDisconnected((__bridge UIScreen *)s); }
static void SCWUnmark(void *ctx, SCScreenRef s) { SCScreenDidConnect((__bridge UIScreen *)s); }
static int SCWIsSusp(void *ctx, SCScreenRef s) { return s && SCIsSuspectScreen((__bridge UIScreen *)s); }
static void SCWMarkSusp(void *ctx, SCScreenRef s) { SCMarkScreenSuspect((__bridge UIScreen *)s); }
static void SCWUnmarkSusp(void *ctx, SCScreenRef s) { SCUnmarkScreenSuspect((__bridge UIScreen *)s); }
static void SCWAttach(void *ctx, SCScreenRef s) { [SCSplitWindow carPlayConnectedToScreen:(__bridge UIScreen *)s]; }
static void SCWTeardown(void *ctx, const char *reason, int markDead) { [SCSplitWindow carPlayDisconnectedWithReason:@(reason) markDead:markDead != 0]; }
static void SCWMinimize(void *ctx, const char *reason) { [SCSplitWindow carPlayUncertainWithReason:@(reason)]; }
static void SCWLog(void *ctx, const char *msg) { SCLog(@"[ket noi] %s", msg); }
static void SCWSchedule(void *ctx, SCTimerKind kind, double delay, unsigned gen, int attempt, SCScreenRef preferred);

static const SCConnWorld *SCWorld(void)
{
    static SCConnWorld w = { NULL, SCWIsListed, SCWIsCar, SCWIsDead, SCWList, SCWAttached, SCWSession, SCWShown, SCWMark, SCWUnmark, SCWIsSusp, SCWMarkSusp, SCWUnmarkSusp,
                             SCWSchedule, SCWAttach, SCWTeardown, SCWMinimize, SCWLog };
    return &w;
}

static void SCWSchedule(void *ctx, SCTimerKind kind, double delay, unsigned gen, int attempt, SCScreenRef preferred)
{
    __weak UIScreen *weakPref = (__bridge UIScreen *)preferred; // het vong doi -> nil, khong de con tro treo
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIScreen *pref = weakPref;
        @try { SCConnOnTimer(&gConn, SCWorld(), kind, gen, attempt, (__bridge const void *)pref); }
        @catch (NSException *e) { SCLog(@"[ket noi] lich %d loi: %@", (int)kind, e.name); }
    });
}

// Chi dung de GHI LOG, sau khi da hanh dong. Khong doc bounds.
static NSString *SCScreenDesc(UIScreen *s)
{
    if (!s) return @"nil";
    SCTri t = SCCarScreenTri(s);
    return [NSString stringWithFormat:@"<UIScreen %p xe=%s da_ngat=%d nghi_ngo=%d>", s, t == SCTriYes ? "CO" : (t == SCTriNo ? "KHONG" : "KHONG RO"), SCIsDeadScreen(s), SCIsSuspectScreen(s)];
}

static void SCLogScreens(NSString *tag, id object)
{
    @try
    {
        UIScreen *obj = [object isKindOfClass:[UIScreen class]] ? object : nil;
        NSMutableArray *a = [NSMutableArray array];
        for (UIScreen *x in [UIScreen screens]) [a addObject:SCScreenDesc(x)];
        SCLog(@"[ket noi] %@ (chan doan sau hanh dong): object %@ (lop %s), dang gan %@; %lu man hinh: %@",
              tag, SCScreenDesc(obj), object ? object_getClassName(object) : "nil", SCScreenDesc([SCSplitWindow attachedCarScreen]),
              (unsigned long)a.count, [a componentsJoinedByString:@", "]);
    }
    @catch (NSException *e) { SCLog(@"[ket noi] %@: khong ghi duoc chan doan (%@)", tag, e.name); }
}

// ---------------------------------------------------------------- SpringBoard
%group SB_CORE

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application
{
    %orig;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIScreenDidConnectNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        SCDiagScreenNote("ket noi", note.object); // NV-02: ghi TRUOC xu ly; khong lam gi khi diagScreenLife TAT
        UIScreen *obj = [note.object isKindOfClass:[UIScreen class]] ? note.object : nil;
        @try { SCConnOnConnect(&gConn, SCWorld(), (__bridge const void *)obj); }
        @catch (NSException *e) { SCLog(@"[ket noi] xu ly ket noi loi: %@", e.name); }
        SCLogScreens(@"thong bao ket noi", note.object);
    }];
    [nc addObserverForName:UIScreenDidDisconnectNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        SCDiagScreenNote("ngat", note.object); // NV-02: ghi TRUOC xu ly (co the gay teardown dong bo)
        UIScreen *obj = [note.object isKindOfClass:[UIScreen class]] ? note.object : nil;
        @try { SCConnOnDisconnect(&gConn, SCWorld(), (__bridge const void *)obj); }
        @catch (NSException *e) { SCLog(@"[ket noi] xu ly ngat loi: %@", e.name); }
        SCLogScreens(@"thong bao ngat", note.object);
    }];

    SCDiagStart(); // NV-02: khong lam gi khi diagScreenLife TAT (mac dinh)

    // Truong hop respring khi dang cam CarPlay
    SCConnOnStartup(&gConn, SCWorld());
}

%end

%end

// ------------------------------------------- Giu app chay khi khoa may / mo app khac
%group SB_FBSCENE

%hook FBScene

- (void)updateSettings:(id)settings withTransitionContext:(id)context completion:(id)completion
{
    // SC-001: khong tra ve som (lam mat completion).
    // SC-008: chi CHUAN BI settings trong @try; ham goc duoc goi DUNG MOT LAN, ngoai @try.
    id fixed = nil;
    // NV-04: khong co app nao tren xe -> khong doc gi them tu scene
    NSString *bid = SCHostedBundleIDs().count ? SCBundleIDForScene(self) : nil;
    if (bid && [SCHostedBundleIDs() containsObject:bid])
    {
        @try
        {
            if ([settings respondsToSelector:NSSelectorFromString(@"isForeground")]
                && objcInvokeT(settings, @"isForeground", BOOL) == NO
                && [settings respondsToSelector:@selector(mutableCopy)])
            {
                id copy = [settings mutableCopy];
                if ([copy respondsToSelector:NSSelectorFromString(@"setForeground:")])
                {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(copy, NSSelectorFromString(@"setForeground:"), YES);
                    if ([copy respondsToSelector:NSSelectorFromString(@"setBackgrounded:")])
                        ((void (*)(id, SEL, BOOL))objc_msgSend)(copy, NSSelectorFromString(@"setBackgrounded:"), NO);
                    fixed = copy;
                }
            }
        }
        @catch (NSException *e)
        {
            fixed = nil; // chuan bi loi -> dung settings goc cua iOS
            SCLog(@"FBScene: khong chuan bi duoc settings cho %@: %@", bid, e);
        }
    }

    if (fixed)
    {
        SCLog(@"Giu %@ o tien canh (iOS dinh dua xuong nen)", bid);
        %orig(fixed, context, completion);
    }
    else
    {
        %orig;
    }
}

%end

%end

// SC-021: kieu tra ve cua ham nay chua chac (int hay BOOL) -> hook thu cong, chon dung bien the theo encoding.
static long long (*orig_bgLock_q)(id, SEL, id, id);
static long long hook_bgLock_q(id self, SEL _cmd, id scene, id settings)
{
    long long r = orig_bgLock_q(self, _cmd, scene, settings);
    if (r)
    {
        NSString *bid = SCBundleIDForScene(scene);
        if (bid && [SCHostedBundleIDs() containsObject:bid]) return 0;
    }
    return r;
}
static int (*orig_bgLock_i)(id, SEL, id, id);
static int hook_bgLock_i(id self, SEL _cmd, id scene, id settings)
{
    int r = orig_bgLock_i(self, _cmd, scene, settings);
    if (r)
    {
        NSString *bid = SCBundleIDForScene(scene);
        if (bid && [SCHostedBundleIDs() containsObject:bid]) return 0;
    }
    return r;
}
static BOOL (*orig_bgLock_B)(id, SEL, id, id);
static BOOL hook_bgLock_B(id self, SEL _cmd, id scene, id settings)
{
    BOOL r = orig_bgLock_B(self, _cmd, scene, settings);
    if (r)
    {
        NSString *bid = SCBundleIDForScene(scene);
        if (bid && [SCHostedBundleIDs() containsObject:bid]) return NO;
    }
    return r;
}

static void SCInstallLockHook(void)
{
    NSString *cls = @"SBSuspendedUnderLockManager", *sel = @"_shouldBeBackgroundUnderLockForScene:withSettings:";
    NSString *actual = nil;
    Class c = objc_getClass(cls.UTF8String);
    // Moi bien the mot ham rieng dung dung kich thuoc kieu tra ve (khong gop kieu - SC-021)
    if (SCMethodMatches(cls, sel, NO, @[@"q@:@@"], &actual))
        MSHookMessageEx(c, NSSelectorFromString(sel), (IMP)hook_bgLock_q, (IMP *)&orig_bgLock_q);
    else if (SCMethodMatches(cls, sel, NO, @[@"i@:@@"], &actual))
        MSHookMessageEx(c, NSSelectorFromString(sel), (IMP)hook_bgLock_i, (IMP *)&orig_bgLock_i);
    else if (SCMethodMatches(cls, sel, NO, @[@"B@:@@"], &actual))
        MSHookMessageEx(c, NSSelectorFromString(sel), (IMP)hook_bgLock_B, (IMP *)&orig_bgLock_B);
    else { SCLog(@"BO QUA hook %@ %@: chu ky %@", cls, sel, actual); return; }
    SCLog(@"Hook %@ %@ [%@]", cls, sel, actual);
}

// --------------------------------------------------------- Chong crash huong xoay
%group SB_SCENEVIEW

%hook SBSceneView

- (void)_updateReferenceSize:(CGSize)size andOrientation:(long long)orientation
{
    // SC-005: chi xu ly scene dang chay tren xe; app tren iPhone giu nguyen hanh vi cua iOS
    if (orientation > 4 && [(id)self respondsToSelector:NSSelectorFromString(@"sceneHandle")])
    {
        SCSplitWindow *w = [SCSplitWindow shared];
        id handle = nil;
        @try { handle = objcInvoke(self, @"sceneHandle"); } @catch (NSException *e) {}
        if (w && handle && [w isHostingSceneHandle:handle])
        {
            SCLog(@"SBSceneView: doi huong %lld -> 3 cho scene tren xe", orientation);
            return %orig(size, 3);
        }
    }
    %orig;
}

%end

%end

// ------------------------------------- Man hinh iPhone khi app dang chay tren xe
%group SB_PLACEHOLDER

%hook SBDeviceApplicationSceneView

%new
- (BOOL)sc_isMainScreenCounterpart
{
    SCSplitWindow *w = [SCSplitWindow shared];
    if (!w) return NO;
    id myHandle = objcInvoke(self, @"sceneHandle");
    for (SCAppSlot *slot in w.liveSlots)
    {
        if (![[slot sceneHandle] isEqual:myHandle]) continue;
        id carSceneView = nil;
        @try { carSceneView = getIvar(getIvar(slot.appViewController, @"_deviceAppViewController"), @"_sceneView"); }
        @catch (NSException *e) {}
        return carSceneView && carSceneView != self;
    }
    return NO;
}

%new
- (void)sc_drawCarPlayPlaceholder
{
    UIView *bg = nil;
    @try { bg = objcInvoke(self, @"backgroundView"); } @catch (NSException *e) {}
    if (bg && ![bg viewWithTag:0x5C]) {
        UILabel *label = [[UILabel alloc] initWithFrame:bg.bounds];
        label.tag = 0x5C;
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        label.text = @"Đang chạy trên màn hình xe";
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = [UIColor whiteColor];
        label.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
        [bg addSubview:label];
        if ([bg respondsToSelector:NSSelectorFromString(@"setWallpaperStyle:")])
            ((void (*)(id, SEL, long long))objc_msgSend)(bg, NSSelectorFromString(@"setWallpaperStyle:"), 18);
    }
    id factory = objcInvoke(objc_getClass("SBApplicationSceneView"), @"defaultDisplayModeAnimationFactory");
    ((void (*)(id, SEL, long long, id, id))objc_msgSend)(self, NSSelectorFromString(@"setDisplayMode:animationFactory:completion:"), 1, factory, nil);
}

- (void)setDisplayMode:(long long)mode animationFactory:(id)factory completion:(id)completion
{
    // App vua duoc mo tren iPhone trong khi dang chay tren xe -> chi hien placeholder
    if (mode == 4 && ((BOOL (*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"sc_isMainScreenCounterpart")))
        return %orig(1, factory, completion);
    %orig;
}

%end

%end

%ctor
{
    if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"]) return;

    // SC-036: bat file log dau tien (ke ca che do an toan) de ghi duoc ca ly do vao che do an toan.
    // Chi ghi log; khong kich hoat hook hay giao dien.
    SCFileLogStart();

    SCCrashGuard();
    SCCheckPreviousSession();
    // SC-036.5: trang thai SAU kiem tra crash/phien (header file log ghi trang thai BAN DAU)
    SCLog(@"[khoi dong] safeMode sau kiem tra = %d", SCSafeMode());

    // SC-011: moi lan SpringBoard khoi dong (ke ca che do an toan), bao moi app tra huong xoay ve mac dinh.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] postNotificationName:SC_RESET_NOTIFICATION object:nil userInfo:nil]; }
        @catch (NSException *e) {}
    });

    // SC-002/SC-026: che do an toan = khong hook gi, khong tao cua so tren xe
    if (SCSafeMode())
    {
        SCLog(@"CHE DO AN TOAN: SplitCar khong hoat dong. Dat safeMode = NO trong vn.splitcar.plist roi respring de bat lai.");
        return;
    }

    SCLog(@"Nap vao SpringBoard 0.2.5 (keepAlive=%d rotation=%d placeholder=%d callMinimize=%d)",
          SCHookEnabled(kSCHookKeepAlive), SCHookEnabled(kSCHookRotationGuard), SCHookEnabled(kSCHookPlaceholder), SCHookEnabled(kSCHookCallMinimize));

    // CallKit chi nap trong SpringBoard (SC-016), khong lien ket vao moi app
    if (SCHookEnabled(kSCHookCallMinimize) || SCTrialSplitEnabled())
        dlopen("/System/Library/Frameworks/CallKit.framework/CallKit", RTLD_LAZY);

    SCLog(@"Che do thu chia doi (trialSplit) = %d", SCTrialSplitEnabled());

    // SC-025: tu kiem tra API (chi ghi log + danh dau; viec chan chia doi nam o SCSplitWindow)
    SCRunSelfCheck();

    if (!SCCanHook(@"SpringBoard", @"applicationDidFinishLaunching:", @[@"v@:@"]))
    {
        SCLog(@"Khong hook duoc SpringBoard -> SplitCar tat.");
        return;
    }
    %init(SB_CORE);

    if (SCHookEnabled(kSCHookKeepAlive))
    {
        if (SCCanHook(@"FBScene", @"updateSettings:withTransitionContext:completion:", @[@"v@:@@@?"])) %init(SB_FBSCENE);
        SCInstallLockHook();
    }
    if (SCHookEnabled(kSCHookRotationGuard) && SCCanHook(@"SBSceneView", @"_updateReferenceSize:andOrientation:", @[@"v@:{CGSize=dd}q"]))
        %init(SB_SCENEVIEW);
    if (SCHookEnabled(kSCHookPlaceholder) && SCCanHook(@"SBDeviceApplicationSceneView", @"setDisplayMode:animationFactory:completion:", @[@"v@:q@@?"]))
        %init(SB_PLACEHOLDER);
}
