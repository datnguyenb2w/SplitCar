#import "../common.h"
#import "../SCSplitWindow.h"

int (*orig_BKSDisplayServicesSetScreenBlanked)(int) = NULL;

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
    return ![key isEqualToString:kSCHookScreenBlank]; // mac dinh: tat ca BAT, rieng screen-blank TAT
}

// Dem so lan SpringBoard khoi dong ma chua chay on dinh duoc 60 giay.
// 3 lan lien tiep -> tu bat che do an toan (chi giu hook phat hien CarPlay).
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [SCPrefs() setInteger:0 forKey:@"unstableBoots"];
        [SCPrefs() synchronize];
    });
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
    NSString *bid = SCBundleIDForScene(self);
    if (bid && [SCHostedBundleIDs() containsObject:bid])
    {
        if ([settings respondsToSelector:NSSelectorFromString(@"isForeground")] && objcInvokeT(settings, @"isForeground", BOOL) == NO)
            return; // khong cho app dang chay tren xe bi day xuong nen
    }
    %orig;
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
    // Scene khong ho tro huong ngua/up mat -> ep ve ngang
    if (orientation > 4) return %orig(size, 3);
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

// ------------------------------------------ Cho phep video/ban do chay khi tat man hinh
static int hook_BKSDisplayServicesSetScreenBlanked(int blanked)
{
    if (blanked == 1 && SCHostedBundleIDs().count > 0)
    {
        orig_BKSDisplayServicesSetScreenBlanked(1);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            orig_BKSDisplayServicesSetScreenBlanked(0); // khong lam sang man hinh that
        });
        return 0;
    }
    return orig_BKSDisplayServicesSetScreenBlanked(blanked);
}

%ctor
{
    if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"]) return;

    SCCrashGuard();
    SCLog(@"Nap vao SpringBoard (safeMode=%d keepAlive=%d rotation=%d placeholder=%d screenBlank=%d)",
          SCSafeMode(), SCHookEnabled(kSCHookKeepAlive), SCHookEnabled(kSCHookRotationGuard),
          SCHookEnabled(kSCHookPlaceholder), SCHookEnabled(kSCHookScreenBlank));

    %init(SB_CORE);
    // Moi hook co cong tac rieng, va chi hook khi class ton tai (tranh crash neu iOS doi ten)
    if (SCHookEnabled(kSCHookKeepAlive))
    {
        if (objc_getClass("FBScene")) %init(SB_FBSCENE);
        if (objc_getClass("SBSuspendedUnderLockManager")) %init(SB_LOCK);
    }
    if (SCHookEnabled(kSCHookRotationGuard) && objc_getClass("SBSceneView")) %init(SB_SCENEVIEW);
    if (SCHookEnabled(kSCHookPlaceholder) && objc_getClass("SBDeviceApplicationSceneView")) %init(SB_PLACEHOLDER);

    if (SCHookEnabled(kSCHookScreenBlank))
    {
        void *sym = dlsym(RTLD_DEFAULT, "BKSDisplayServicesSetScreenBlanked");
        if (sym)
            MSHookFunction(sym, (void *)hook_BKSDisplayServicesSetScreenBlanked, (void **)&orig_BKSDisplayServicesSetScreenBlanked);
    }
}
