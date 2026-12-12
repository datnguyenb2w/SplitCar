#import "../common.h"

// Nap vao app nguoi dung: nhan lenh ep huong xoay tu SpringBoard khi app dang o tren xe
static long long gOrientationOverride = -1;

static void SCRotateAllWindows(long long orientation)
{
    NSMutableArray *windows = [NSMutableArray array];
    if (@available(iOS 13.0, *))
    {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes)
            if ([scene isKindOfClass:[UIWindowScene class]])
                [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
    }
    if (!windows.count) [windows addObjectsFromArray:[UIApplication sharedApplication].windows];

    for (UIWindow *w in windows)
    {
        if ([w respondsToSelector:NSSelectorFromString(@"_setRotatableViewOrientation:duration:force:")])
            ((void (*)(id, SEL, long long, double, BOOL))objc_msgSend)(w, NSSelectorFromString(@"_setRotatableViewOrientation:duration:force:"), orientation, 0.0, YES);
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

    %init(APPS);

    [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] addObserverForName:SC_ORIENTATION_NOTIFICATION object:bid queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        gOrientationOverride = [note.userInfo[@"orientation"] longLongValue];
        long long target = gOrientationOverride;
        if (target <= 0) target = MAX(1, (long long)[[UIDevice currentDevice] orientation]);
        if (target > 4) target = 1;
        SCRotateAllWindows(target);
    }];
}
