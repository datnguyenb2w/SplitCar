#import "../common.h"
#import "../SCSplitWindow.h"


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
        id client = objcInvoke(scene, @"client");
        if ([client respondsToSelector:NSSelectorFromString(@"process")])
            return objcInvoke(objcInvoke(client, @"process"), @"bundleIdentifier");
    }
    @catch (NSException *e) {}
    return nil;
}

// SC-028: moi su kien ket noi/ngat co mot so the he. Lenh hen gio cua the he cu bi bo qua,
// nen cam rut lien tiep chi dan toi MOT lan kiem tra cuoi cung.
static NSUInteger gConnectionGeneration = 0;

// SC-039.1: neu thong bao ket noi co note.object la man hinh xe thi uu tien man hinh do.
static void SCScheduleCarPlayCheck(double delay, NSString *reason, UIScreen *preferred)
{
    NSUInteger gen = ++gConnectionGeneration;
    __weak UIScreen *weakPreferred = preferred;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gConnectionGeneration)
        {
            SCLog(@"[ket noi] bo qua kiem tra cu (%@, the he %lu)", reason, (unsigned long)gen);
            return;
        }
        UIScreen *pref = weakPreferred;
        UIScreen *car = nil;
        if (pref && SCIsCarScreen(pref) && !SCIsDeadScreen(pref) && [[UIScreen screens] containsObject:pref]) car = pref;
        else car = SCCarPlayScreen();
        SCLog(@"[ket noi] kiem tra (%@): man hinh xe %@%@", reason, car ? [NSString stringWithFormat:@"%p", car] : @"KHONG",
              (car && car == pref) ? @" (tu note.object)" : @"");
        if (car) [SCSplitWindow carPlayConnectedToScreen:car];
        else [SCSplitWindow carPlayDisconnectedWithReason:@"kiem tra ket noi: khong co man hinh xe"];
    });
}

// SC-039 (0.2.5-7, sua 0.2.5-7.1 theo Codex 01 / Bo):
// - Thong bao ngat co note.object DUNG man hinh dang gan -> teardown ngay.
// - note.object la UIScreen KHONG phai man hinh xe -> man hinh khong lien quan, chi ghi log (SC-039.2).
// - Con lai: kiem tra 3 lan / 1 giay; khong ket luan duoc -> chi thu nho, theo doi them 60 giay.
// - Duong xu ly NGAT khong bao gio tao cua so (SC-039.1). Chi duong KET NOI moi tao.
static NSString *SCScreenDesc(UIScreen *s)
{
    if (!s) return @"nil";
    return [NSString stringWithFormat:@"<UIScreen %p xe=%d da_ngat=%d %.0fx%.0f>", s, SCIsCarScreen(s), SCIsDeadScreen(s), s.bounds.size.width, s.bounds.size.height];
}

static NSString *SCScreensDesc(void)
{
    NSMutableArray *a = [NSMutableArray array];
    for (UIScreen *s in [UIScreen screens]) [a addObject:SCScreenDesc(s)];
    return [NSString stringWithFormat:@"%lu man hinh: %@", (unsigned long)a.count, [a componentsJoinedByString:@", "]];
}

// Tra ve YES neu da ket luan, NO neu chua chac. KHONG tao cua so.
static BOOL SCEvaluateDisconnect(NSString *tag)
{
    UIScreen *attached = [SCSplitWindow attachedCarScreen];
    BOOL listed = attached && [[UIScreen screens] containsObject:attached];
    UIScreen *car = SCCarPlayScreen();
    SCLog(@"[ket noi] %@: dang gan %@ (con trong danh sach: %@), man hinh xe hop le %@; %@",
          tag, SCScreenDesc(attached), listed ? @"CO" : @"KHONG", SCScreenDesc(car), SCScreensDesc());
    if (!attached)
    {
        SCLog(@"[ket noi] %@: khong co cua so -> khong lam gi (duong ngat khong tao cua so)", tag);
        return YES;
    }
    if (!listed)
    {
        [SCSplitWindow carPlayDisconnectedWithReason:@"man hinh xe dang gan khong con trong danh sach"];
        return YES;
    }
    if (!car)
    {
        [SCSplitWindow carPlayDisconnectedWithReason:@"khong con man hinh xe hop le"];
        return YES;
    }
    return NO;
}

static void SCSlowDisconnectWatch(NSUInteger gen, int round)
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gConnectionGeneration) return;
        if (SCEvaluateDisconnect([NSString stringWithFormat:@"theo doi them %d/12", round])) return;
        if (round < 12) SCSlowDisconnectWatch(gen, round + 1);
        else SCLog(@"[ket noi] sau 60 giay van khong xac dinh duoc -> giu bong bong thu gon");
    });
}

static void SCDisconnectCheck(NSUInteger gen, int attempt)
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != gConnectionGeneration)
        {
            SCLog(@"[ket noi] bo qua kiem tra ngat cu (lan %d, the he %lu)", attempt, (unsigned long)gen);
            return;
        }
        if (SCEvaluateDisconnect([NSString stringWithFormat:@"kiem tra ngat %d/3", attempt])) return;
        if (attempt < 3) { SCDisconnectCheck(gen, attempt + 1); return; }
        [SCSplitWindow carPlayUncertainWithReason:@"3 lan kiem tra van thay man hinh xe"];
        SCSlowDisconnectWatch(gen, 1);
    });
}

// ---------------------------------------------------------------- SpringBoard
%group SB_CORE

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application
{
    %orig;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIScreenDidConnectNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        UIScreen *obj = [note.object isKindOfClass:[UIScreen class]] ? note.object : nil;
        SCLog(@"[ket noi] thong bao ket noi: object %@ (lop %s)", SCScreenDesc(obj), note.object ? object_getClassName(note.object) : "nil");
        SCScreenDidConnect(obj); // SC-039.1: chi o day moi bo danh dau da ngat
        // Doi CarPlay dung giao dien xong roi moi tao bong bong (thu gon, khong tu mo chia doi)
        SCScheduleCarPlayCheck(3.0, @"man hinh ket noi", SCIsCarScreen(obj) ? obj : nil);
    }];
    [nc addObserverForName:UIScreenDidDisconnectNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        UIScreen *obj = [note.object isKindOfClass:[UIScreen class]] ? note.object : nil;
        UIScreen *attached = [SCSplitWindow attachedCarScreen];
        BOOL objIsCar = SCIsCarScreen(obj);
        SCLog(@"[ket noi] thong bao ngat: object %@ (lop %s), dang gan %@; %@",
              SCScreenDesc(obj), note.object ? object_getClassName(note.object) : "nil", SCScreenDesc(attached), SCScreensDesc());
        if (obj && obj == attached)
        {
            ++gConnectionGeneration; // huy moi kiem tra dang cho
            [SCSplitWindow carPlayDisconnectedWithReason:@"thong bao ngat dung man hinh xe"];
            return;
        }
        if (obj && !objIsCar)
        {
            // SC-039.2: man hinh khong lien quan (vd AirPlay). Khong huy kiem tra dang cho, khong thu nho.
            SCLog(@"[ket noi] man hinh khong phai cua xe -> bo qua");
            return;
        }
        if (objIsCar) SCMarkScreenDisconnected(obj); // man hinh xe khac bao ngat
        NSUInteger gen = ++gConnectionGeneration;
        SCDisconnectCheck(gen, 1);
    }];

    // Truong hop respring khi dang cam CarPlay
    SCScheduleCarPlayCheck(5.0, @"SpringBoard khoi dong", nil);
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
    NSString *bid = SCBundleIDForScene(self);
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
    if (SCHookEnabled(kSCHookCallMinimize))
        dlopen("/System/Library/Frameworks/CallKit.framework/CallKit", RTLD_LAZY);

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
