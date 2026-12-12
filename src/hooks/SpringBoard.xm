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




// --------------------------------------------------------- Chong crash huong xoay


// ------------------------------------- Man hinh iPhone khi app dang chay tren xe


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

    SCLog(@"Nap vao SpringBoard");
    %init(SB_CORE);
    // Chi hook khi class ton tai (tranh crash neu iOS doi ten)
// Disabled for stability:     if (objc_getClass("FBScene")) %init(SB_FBSCENE);
// Disabled for stability:     if (objc_getClass("SBSuspendedUnderLockManager")) %init(SB_LOCK);
// Disabled for stability:     if (objc_getClass("SBSceneView")) %init(SB_SCENEVIEW);
// Disabled for stability:     if (objc_getClass("SBDeviceApplicationSceneView")) %init(SB_PLACEHOLDER);

// Disabled:     if (sym)
// Disabled:         MSHookFunction(sym, (void *)hook_BKSDisplayServicesSetScreenBlanked, (void **)&orig_BKSDisplayServicesSetScreenBlanked);
}
