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

// SC-003: chi hook khi class VA method ton tai, va so tham so khop.
// Ghi type encoding vao log de doi chieu chu ky tren iOS 16.7.10.
static BOOL SCCanHook(NSString *className, NSArray<NSString *> *selectors)
{
    Class cls = objc_getClass(className.UTF8String);
    if (!cls) { SCLog(@"BO QUA hook %@: khong co class", className); return NO; }
    for (NSString *selName in selectors)
    {
        Method m = class_getInstanceMethod(cls, NSSelectorFromString(selName));
        if (!m) { SCLog(@"BO QUA hook %@: khong co method %@", className, selName); return NO; }
        unsigned expected = 2 + (unsigned)[[selName componentsSeparatedByString:@":"] count] - 1;
        unsigned actual = method_getNumberOfArguments(m);
        if (actual != expected)
        {
            SCLog(@"BO QUA hook %@ %@: so tham so %u, mong doi %u", className, selName, actual, expected);
            return NO;
        }
        SCLog(@"Hook %@ %@ [%s]", className, selName, method_getTypeEncoding(m));
    }
    return YES;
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

static void SCCheckCarPlayScreen(void)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (SCCarPlayScreen())
            [SCSplitWindow carPlayConnected];
        else
            [SCSplitWindow carPlayDisconnected];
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
        // Doi CarPlay dung giao dien xong roi moi tao bong bong
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SCCheckCarPlayScreen(); });
    }];
    [nc addObserverForName:UIScreenDidDisconnectNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        SCCheckCarPlayScreen();
    }];

    // Truong hop respring khi dang cam CarPlay
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SCCheckCarPlayScreen(); });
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

%group SB_LOCK

%hook SBSuspendedUnderLockManager

- (int)_shouldBeBackgroundUnderLockForScene:(id)scene withSettings:(id)settings
{
    int result = %orig;
    if (result)
    {
        NSString *bid = SCBundleIDForScene(scene);
        if (bid && [SCHostedBundleIDs() containsObject:bid]) return 0;
    }
    return result;
}

%end

%end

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

    SCCrashGuard();

    // SC-011: moi lan SpringBoard khoi dong (ke ca che do an toan), bao moi app tra huong xoay ve mac dinh.
    // App con song tu phien truoc (vi du SpringBoard vua crash) se khong bi ket o huong da ep.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] postNotificationName:SC_RESET_NOTIFICATION object:nil userInfo:nil]; }
        @catch (NSException *e) {}
    });

    // SC-002: che do an toan = khong hook gi, khong tao cua so tren xe
    if (SCSafeMode())
    {
        SCLog(@"CHE DO AN TOAN: SplitCar khong hoat dong. Dat safeMode = NO trong vn.splitcar.plist roi respring de bat lai.");
        return;
    }

    SCLog(@"Nap vao SpringBoard 0.2.4 (keepAlive=%d rotation=%d placeholder=%d)",
          SCHookEnabled(kSCHookKeepAlive), SCHookEnabled(kSCHookRotationGuard), SCHookEnabled(kSCHookPlaceholder));

    if (!SCCanHook(@"SpringBoard", @[@"applicationDidFinishLaunching:"]))
    {
        SCLog(@"Khong hook duoc SpringBoard -> SplitCar tat.");
        return;
    }
    %init(SB_CORE);

    if (SCHookEnabled(kSCHookKeepAlive))
    {
        if (SCCanHook(@"FBScene", @[@"updateSettings:withTransitionContext:completion:"])) %init(SB_FBSCENE);
        if (SCCanHook(@"SBSuspendedUnderLockManager", @[@"_shouldBeBackgroundUnderLockForScene:withSettings:"])) %init(SB_LOCK);
    }
    if (SCHookEnabled(kSCHookRotationGuard) && SCCanHook(@"SBSceneView", @[@"_updateReferenceSize:andOrientation:"]))
        %init(SB_SCENEVIEW);
    if (SCHookEnabled(kSCHookPlaceholder) && SCCanHook(@"SBDeviceApplicationSceneView", @[@"setDisplayMode:animationFactory:completion:"]))
        %init(SB_PLACEHOLDER);
}
