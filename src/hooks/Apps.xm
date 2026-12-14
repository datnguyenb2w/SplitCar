#import "../common.h"

// Nap vao app nguoi dung. SC-004: KHONG hook gi luc khoi dong; chi cai hook xoay
// khi SpringBoard bao app nay vua duoc dua len xe. App binh thuong khong bi dong toi.
static long long gOrientationOverride = -1;
static BOOL gHooksInstalled = NO;

static void SCRotateAllWindows(long long orientation)
{
    NSMutableArray *windows = [NSMutableArray array];
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes)
        if ([scene isKindOfClass:[UIWindowScene class]])
            [windows addObjectsFromArray:((UIWindowScene *)scene).windows];

    SEL sel = NSSelectorFromString(@"_setRotatableViewOrientation:duration:force:");
    for (UIWindow *w in windows)
    {
        if ([w respondsToSelector:sel])
            ((void (*)(id, SEL, long long, double, BOOL))objc_msgSend)(w, sel, orientation, 0.0, YES);
    }
}

%group APPS

%hook UIWindow

- (void)_setRotatableViewOrientation:(long long)orientation duration:(double)duration force:(BOOL)force
{
    if (gOrientationOverride > 0) return %orig(gOrientationOverride, duration, force);
    %orig;
}

%end

%end

%ctor
{
    NSString *path = [[NSBundle mainBundle] bundlePath];
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier];
    if (![path hasSuffix:@".app"] || !bid || [bid isEqualToString:@"com.apple.springboard"]) return;

    // SC-011: SpringBoard vua khoi dong lai -> bo ep huong (hook neu da cai se chi goi ham goc)
    [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] addObserverForName:SC_RESET_NOTIFICATION object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        if (!gHooksInstalled || gOrientationOverride <= 0) return;
        gOrientationOverride = -1;
        long long target = (long long)[[UIDevice currentDevice] orientation];
        if (target < 1 || target > 4) target = 1;
        SCRotateAllWindows(target);
        SCLog(@"%@: SpringBoard khoi dong lai -> bo ep huong xoay", bid);
    }];

    [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] addObserverForName:SC_ORIENTATION_NOTIFICATION object:bid queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        long long requested = [note.userInfo[@"orientation"] longLongValue];

        if (!gHooksInstalled)
        {
            if (requested <= 0) return; // app chua tung len xe -> khong can lam gi
            // SC-033: kiem tra DAY DU chu ky (long long, double, BOOL) truoc khi hook
            NSString *actual = nil;
            if (!SCMethodMatches(@"UIWindow", @"_setRotatableViewOrientation:duration:force:", NO, @[@"v@:qdB"], &actual))
            {
                SCLog(@"%@: bo qua hook xoay, chu ky %@ khong khop v@:qdB", bid, actual);
                return;
            }
            %init(APPS);
            gHooksInstalled = YES;
            SCLog(@"%@: cai hook xoay (app dang chay tren xe)", bid);
        }

        gOrientationOverride = requested;
        long long target = requested;
        if (target <= 0) target = MAX(1, (long long)[[UIDevice currentDevice] orientation]);
        if (target > 4) target = 1;
        SCRotateAllWindows(target);
    }];
}
