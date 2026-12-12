#import "common.h"
#import "SCSplitWindow.h"
#import "SCAppPicker.h"

static SCSplitWindow *gShared = nil;

UIScreen *SCCarPlayScreen(void)
{
    for (UIScreen *screen in [UIScreen screens])
    {
        if ([screen respondsToSelector:NSSelectorFromString(@"_isCarScreen")] && objcInvokeT(screen, @"_isCarScreen", BOOL))
            return screen;
    }
    return nil;
}

static id SCCarPlayCADisplay(void)
{
    id device = objcInvoke(objc_getClass("AVExternalDevice"), @"currentCarPlayExternalDevice");
    if (!device) return nil;
    NSArray *ids = objcInvoke(device, @"screenIDs");
    NSString *uid = ids.firstObject;
    for (id display in objcInvoke(objc_getClass("CADisplay"), @"displays"))
    {
        if ([uid isEqualToString:objcInvoke(display, @"uniqueId")]) return display;
    }
    return nil;
}

// Phat hien tweak khac cung dua app len CarPlay (de canh bao xung dot)
static NSString *SCConflictingTweak(void)
{
    NSArray *dirs = @[@"/var/jb/Library/MobileSubstrate/DynamicLibraries", @"/Library/MobileSubstrate/DynamicLibraries"];
    for (NSString *dir in dirs)
        for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil])
        {
            NSString *l = f.lowercaseString;
            if ([l hasSuffix:@".dylib"] && ([l containsString:@"carbridge"] || [l containsString:@"carplayenable"] || [l containsString:@"sideplay"]))
                return f.stringByDeletingPathExtension;
        }
    return nil;
}

typedef NS_ENUM(NSInteger, SCSide) { SCSideLeft = 0, SCSideRight = 1 };

@interface SCSplitWindow () <SCAppPickerDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIView *rootView;
@property (nonatomic, strong) UIView *dockView;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) UIButton *bubble;
@property (nonatomic, strong) UIButton *leftAppButton;
@property (nonatomic, strong) UIButton *rightAppButton;
@property (nonatomic, strong) UIButton *modeButton;
@property (nonatomic, strong) SCAppSlot *leftSlot;
@property (nonatomic, strong) SCAppSlot *rightSlot;
@property (nonatomic, strong) UIButton *leftEmpty;
@property (nonatomic, strong) UIButton *rightEmpty;
@property (nonatomic, strong) SCAppPicker *picker;
@property (nonatomic, strong) UILabel *toast;
@property (nonatomic, strong) NSUserDefaults *prefs;
@property (nonatomic) CGRect fullFrame;
@property (nonatomic) CGPoint bubbleOrigin;
@property (nonatomic) BOOL expanded;
@end

@implementation SCSplitWindow

+ (instancetype)shared { return gShared; }

+ (void)carPlayConnected
{
    if (gShared) return;
    @try
    {
        gShared = [[SCSplitWindow alloc] init];
    }
    @catch (NSException *e)
    {
        SCLog(@"Khong tao duoc cua so CarPlay: %@", e);
        gShared = nil;
    }
}

+ (void)carPlayDisconnected
{
    if (!gShared) return;
    [gShared tearDownSlots];
    gShared.window.hidden = YES;
    gShared = nil;
}

- (instancetype)init
{
    if ((self = [super init]))
    {
        _prefs = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
        [self createWindow];
        [self buildUI];
        [self minimize];
        self.window.hidden = NO;
    }
    return self;
}

- (void)createWindow
{
    UIScreen *carScreen = SCCarPlayScreen();
    id displayConfiguration = nil;

    // Cach 1: lay cau hinh man hinh tu UIScreen cua xe
    if (carScreen)
    {
        for (NSString *sel in @[@"displayConfiguration", @"_displayConfiguration"])
        {
            if ([carScreen respondsToSelector:NSSelectorFromString(sel)])
            {
                displayConfiguration = objcInvoke(carScreen, sel);
                if (displayConfiguration) break;
            }
        }
    }
    // Cach 2: nhu carplay-cast (CADisplay -> FBSDisplayConfiguration)
    if (!displayConfiguration)
    {
        id caDisplay = SCCarPlayCADisplay();
        if (caDisplay)
            displayConfiguration = ((id (*)(id, SEL, id, BOOL))objc_msgSend)([objc_getClass("FBSDisplayConfiguration") alloc], NSSelectorFromString(@"initWithCADisplay:isMainDisplay:"), caDisplay, NO);
    }

    SCLog(@"[window] man hinh xe: UIScreen=%@ displayConfiguration=%@", carScreen ? @"co" : @"khong", displayConfiguration ? @"co" : @"khong");
    if (displayConfiguration)
        self.window = objcInvoke_1([objc_getClass("UIRootSceneWindow") alloc], @"initWithDisplayConfiguration:", displayConfiguration);

    // Cach 3: UIWindow gan vao screen
    if (!self.window && carScreen)
    {
        self.window = [[UIWindow alloc] initWithFrame:carScreen.bounds];
        self.window.screen = carScreen;
        SCLog(@"[window] dung cach 3 (UIWindow.screen)");
    }

    if (!self.window)
        [NSException raise:@"SplitCarNoCarScreen" format:@"Khong tim thay man hinh CarPlay"];

    self.fullFrame = self.window.frame;
    self.window.windowLevel = UIWindowLevelAlert + 10;
    self.window.backgroundColor = [UIColor clearColor];
    SCLog(@"Cua so CarPlay: %@", NSStringFromCGRect(self.fullFrame));
}

#pragma mark - UI

- (UIButton *)dockButtonWithSymbol:(NSString *)symbol action:(SEL)action
{
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = [UIColor whiteColor];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIButton *)appIconButtonWithAction:(SEL)action
{
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.layer.cornerRadius = 9;
    b.clipsToBounds = YES;
    b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.15];
    b.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIButton *)emptySlotButtonWithAction:(SEL)action
{
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
    b.layer.cornerRadius = 10;
    b.tintColor = [UIColor whiteColor];
    b.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    b.titleLabel.numberOfLines = 0;
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    [b setTitle:@"＋\nChọn ứng dụng" forState:UIControlStateNormal];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)buildUI
{
    CGRect full = CGRectMake(0, 0, self.fullFrame.size.width, self.fullFrame.size.height);

    self.rootView = [[UIView alloc] initWithFrame:full];
    self.rootView.backgroundColor = [UIColor colorWithWhite:0.03 alpha:1];
    [self.window addSubview:self.rootView];

    self.dockView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, SC_DOCK_WIDTH, full.size.height)];
    self.dockView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1];
    [self.rootView addSubview:self.dockView];

    self.contentView = [[UIView alloc] initWithFrame:CGRectMake(SC_DOCK_WIDTH, 0, full.size.width - SC_DOCK_WIDTH, full.size.height)];
    [self.rootView addSubview:self.contentView];

    self.leftAppButton = [self appIconButtonWithAction:@selector(pickLeft)];
    self.rightAppButton = [self appIconButtonWithAction:@selector(pickRight)];
    UIButton *swap = [self dockButtonWithSymbol:@"arrow.left.arrow.right" action:@selector(swapSides)];
    UIButton *ratio = [self dockButtonWithSymbol:@"rectangle.split.2x1" action:@selector(cycleRatio)];
    self.modeButton = [self dockButtonWithSymbol:@"aspectratio" action:@selector(toggleMode)];
    UIButton *close = [self dockButtonWithSymbol:@"xmark.circle.fill" action:@selector(minimize)];

    NSArray *buttons = @[self.leftAppButton, self.rightAppButton, swap, ratio, self.modeButton, close];
    CGFloat slot = full.size.height / buttons.count;
    for (NSUInteger i = 0; i < buttons.count; i++)
    {
        UIButton *b = buttons[i];
        CGFloat size = (b == self.leftAppButton || b == self.rightAppButton) ? 40 : 44;
        b.frame = CGRectMake((SC_DOCK_WIDTH - size) / 2, slot * i + (slot - size) / 2, size, size);
        [self.dockView addSubview:b];
    }

    self.leftEmpty = [self emptySlotButtonWithAction:@selector(pickLeft)];
    self.rightEmpty = [self emptySlotButtonWithAction:@selector(pickRight)];
    [self.contentView addSubview:self.leftEmpty];
    [self.contentView addSubview:self.rightEmpty];

    // Bong bong thu nho
    self.bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    self.bubble.frame = CGRectMake(0, 0, 56, 56);
    self.bubble.layer.cornerRadius = 28;
    self.bubble.backgroundColor = [UIColor colorWithRed:0.1 green:0.55 blue:0.3 alpha:0.95];
    self.bubble.tintColor = [UIColor whiteColor];
    [self.bubble setImage:[UIImage systemImageNamed:@"rectangle.split.2x1.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22]] forState:UIControlStateNormal];
    [self.bubble addTarget:self action:@selector(expand) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleBubblePan:)];
    [self.bubble addGestureRecognizer:pan];
    [self.window addSubview:self.bubble];

    NSArray *savedOrigin = [self.prefs arrayForKey:@"bubbleOrigin"];
    if (savedOrigin.count == 2)
        self.bubbleOrigin = CGPointMake([savedOrigin[0] doubleValue], [savedOrigin[1] doubleValue]);
    else
        self.bubbleOrigin = CGPointMake(full.size.width - 70, full.size.height - 70);

    self.toast = [[UILabel alloc] initWithFrame:CGRectZero];
    self.toast.numberOfLines = 0;
    self.toast.font = [UIFont systemFontOfSize:13];
    self.toast.textColor = [UIColor whiteColor];
    self.toast.backgroundColor = [UIColor colorWithRed:0.6 green:0.1 blue:0.1 alpha:0.9];
    self.toast.layer.cornerRadius = 8;
    self.toast.clipsToBounds = YES;
    self.toast.alpha = 0;
    [self.rootView addSubview:self.toast];

    [self updateModeButton];
}

- (void)showError:(NSString *)text
{
    SCLog(@"LOI: %@", text);
    CGFloat w = self.contentView.bounds.size.width - 20;
    self.toast.text = [NSString stringWithFormat:@"  SplitCar lỗi: %@  ", text];
    CGSize fit = [self.toast sizeThatFits:CGSizeMake(w, 200)];
    self.toast.frame = CGRectMake(SC_DOCK_WIDTH + 10, 10, MIN(w, fit.width + 10), MIN(200, fit.height + 10));
    [self.rootView bringSubviewToFront:self.toast];
    self.toast.alpha = 1;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.3 animations:^{ self.toast.alpha = 0; }];
    });
}

#pragma mark - Expand / minimize

- (void)expand
{
    if (self.expanded) return;
    SCLog(@"[window] mo chia doi");
    self.expanded = YES;
    self.bubble.hidden = YES;
    self.window.frame = self.fullFrame;
    self.rootView.hidden = NO;
    self.rootView.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ self.rootView.alpha = 1; }];

    NSString *left = [self.prefs stringForKey:kSCLeftApp];
    NSString *right = [self.prefs stringForKey:kSCRightApp];
    if (left) [self setApp:left forSide:SCSideLeft];
    if (right) [self setApp:right forSide:SCSideRight];
    [self relayout];

    if (!left && !right) [self pickLeft];

    NSString *conflict = SCConflictingTweak();
    if (conflict)
    {
        SCLog(@"[window] CANH BAO: phat hien %@ cung can thiep CarPlay", conflict);
        [self showError:[NSString stringWithFormat:@"Phát hiện %@ đang cài – có thể xung đột. Nên tắt khi thử SplitCar.", conflict]];
    }
}

- (void)minimize
{
    SCLog(@"[window] thu nho");
    [self.picker removeFromSuperview];
    self.picker = nil;
    [self tearDownSlots];
    self.expanded = NO;
    self.rootView.hidden = YES;

    // Thu cua so lai bang bong bong -> cham ra ngoai se toi giao dien CarPlay goc
    self.window.frame = CGRectMake(self.fullFrame.origin.x + self.bubbleOrigin.x, self.fullFrame.origin.y + self.bubbleOrigin.y, 56, 56);
    self.bubble.frame = CGRectMake(0, 0, 56, 56);
    self.bubble.hidden = NO;
    [self.window bringSubviewToFront:self.bubble];
}

- (void)handleBubblePan:(UIPanGestureRecognizer *)pan
{
    // Toa do co dinh tren man hinh xe (cua so dang di chuyen nen khong dung toa do cua so)
    CGPoint inWindow = [pan locationInView:self.window];
    CGPoint p = CGPointMake(inWindow.x + self.window.frame.origin.x, inWindow.y + self.window.frame.origin.y);
    static CGPoint start, startOrigin;
    if (pan.state == UIGestureRecognizerStateBegan) { start = p; startOrigin = self.bubbleOrigin; return; }

    CGRect f = self.window.frame;
    f.origin.x = MAX(0, MIN(self.fullFrame.size.width - 56, startOrigin.x + p.x - start.x));
    f.origin.y = MAX(0, MIN(self.fullFrame.size.height - 56, startOrigin.y + p.y - start.y));
    self.window.frame = f;
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled)
    {
        self.bubbleOrigin = f.origin;
        [self.prefs setObject:@[@(f.origin.x), @(f.origin.y)] forKey:@"bubbleOrigin"];
    }
}

#pragma mark - Slots

- (NSArray<SCAppSlot *> *)liveSlots
{
    NSMutableArray *a = [NSMutableArray array];
    if (self.leftSlot) [a addObject:self.leftSlot];
    if (self.rightSlot) [a addObject:self.rightSlot];
    return a;
}

- (BOOL)isHostingSceneHandle:(id)sceneHandle
{
    for (SCAppSlot *s in self.liveSlots)
        if ([[s sceneHandle] isEqual:sceneHandle]) return YES;
    return NO;
}

- (void)tearDownSlots
{
    [self.leftSlot tearDown];
    [self.rightSlot tearDown];
    self.leftSlot = nil;
    self.rightSlot = nil;
    [self updateDockIcons];
}

- (void)setApp:(NSString *)bundleID forSide:(SCSide)side
{
    SCAppSlot *other = (side == SCSideLeft) ? self.rightSlot : self.leftSlot;
    if ([other.bundleID isEqualToString:bundleID])
    {
        // Cung 1 app khong the chay 2 noi -> doi cho cho nhau
        [self swapSides];
        return;
    }

    SCAppSlot *old = (side == SCSideLeft) ? self.leftSlot : self.rightSlot;
    if ([old.bundleID isEqualToString:bundleID]) return;
    SCLog(@"[window] dat %@ cho ben %@", bundleID, side == SCSideLeft ? @"trai" : @"phai");
    [old tearDown];

    SCAppSlot *slot = nil;
    @try
    {
        slot = [[SCAppSlot alloc] initWithBundleIdentifier:bundleID];
        slot.delegate = self;
        slot.fitMode = [self.prefs boolForKey:kSCFitMode];
        [self.contentView addSubview:slot.containerView];
    }
    @catch (NSException *e)
    {
        [self showError:[NSString stringWithFormat:@"%@ — %@", bundleID, e.reason]];
        [slot tearDown];
        [SCHostedBundleIDs() removeObject:bundleID];
        slot = nil;
    }

    if (side == SCSideLeft) self.leftSlot = slot; else self.rightSlot = slot;
    [self.prefs setObject:(slot ? bundleID : nil) forKey:(side == SCSideLeft ? kSCLeftApp : kSCRightApp)];
    [self updateDockIcons];
    [self relayout];
}

- (void)appSlotAppDidDie:(SCAppSlot *)slot
{
    if (slot == self.leftSlot) { [slot tearDown]; self.leftSlot = nil; }
    if (slot == self.rightSlot) { [slot tearDown]; self.rightSlot = nil; }
    [self updateDockIcons];
    [self relayout];
}

- (void)relayout
{
    CGRect b = self.contentView.bounds;
    CGFloat pad = 6, gap = 6;
    CGFloat usable = b.size.width - pad * 2 - gap;
    NSInteger ratio = [self.prefs integerForKey:kSCRatio];
    CGFloat leftFrac = (ratio == 1) ? 0.6 : (ratio == 2) ? 0.4 : 0.5;
    CGFloat lw = round(usable * leftFrac);
    CGRect leftFrame = CGRectMake(pad, pad, lw, b.size.height - pad * 2);
    CGRect rightFrame = CGRectMake(pad + lw + gap, pad, usable - lw, b.size.height - pad * 2);

    self.leftEmpty.frame = leftFrame;
    self.rightEmpty.frame = rightFrame;
    self.leftEmpty.hidden = (self.leftSlot != nil);
    self.rightEmpty.hidden = (self.rightSlot != nil);

    [self.leftSlot layoutInFrame:leftFrame];
    [self.rightSlot layoutInFrame:rightFrame];
    if (self.picker) [self.contentView bringSubviewToFront:self.picker];
}

- (void)updateDockIcons
{
    for (NSNumber *n in @[@(SCSideLeft), @(SCSideRight)])
    {
        SCSide side = (SCSide)n.integerValue;
        UIButton *b = (side == SCSideLeft) ? self.leftAppButton : self.rightAppButton;
        NSString *bid = ((side == SCSideLeft) ? self.leftSlot : self.rightSlot).bundleID;
        UIImage *img = nil;
        if (bid)
            img = ((id (*)(id, SEL, id, int, CGFloat))objc_msgSend)(objc_getClass("UIImage"), NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:"), bid, 2, [UIScreen mainScreen].scale);
        if (img)
        {
            [b setImage:img forState:UIControlStateNormal];
            [b setTitle:nil forState:UIControlStateNormal];
        }
        else
        {
            [b setImage:nil forState:UIControlStateNormal];
            [b setTitle:(side == SCSideLeft ? @"1" : @"2") forState:UIControlStateNormal];
        }
    }
}

- (void)updateModeButton
{
    BOOL fit = [self.prefs boolForKey:kSCFitMode];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium];
    [self.modeButton setImage:[UIImage systemImageNamed:(fit ? @"rectangle.compress.vertical" : @"aspectratio") withConfiguration:cfg] forState:UIControlStateNormal];
}

#pragma mark - Dock actions

- (void)pickLeft { [self showPickerForSide:SCSideLeft]; }
- (void)pickRight { [self showPickerForSide:SCSideRight]; }

- (void)showPickerForSide:(SCSide)side
{
    [self.picker removeFromSuperview];
    self.picker = [[SCAppPicker alloc] initWithFrame:self.contentView.bounds side:side];
    self.picker.delegate = self;
    [self.contentView addSubview:self.picker];
}

- (void)appPicker:(SCAppPicker *)picker didPickBundleID:(NSString *)bundleID
{
    NSInteger side = picker.side;
    [picker removeFromSuperview];
    self.picker = nil;
    if (bundleID) [self setApp:bundleID forSide:(SCSide)side];
}

- (void)swapSides
{
    SCAppSlot *l = self.leftSlot;
    self.leftSlot = self.rightSlot;
    self.rightSlot = l;
    [self.prefs setObject:self.leftSlot.bundleID forKey:kSCLeftApp];
    [self.prefs setObject:self.rightSlot.bundleID forKey:kSCRightApp];
    [self updateDockIcons];
    [UIView animateWithDuration:0.25 animations:^{ [self relayout]; }];
}

- (void)cycleRatio
{
    NSInteger r = ([self.prefs integerForKey:kSCRatio] + 1) % 3;
    [self.prefs setInteger:r forKey:kSCRatio];
    [UIView animateWithDuration:0.25 animations:^{ [self relayout]; }];
}

- (void)toggleMode
{
    BOOL fit = ![self.prefs boolForKey:kSCFitMode];
    [self.prefs setBool:fit forKey:kSCFitMode];
    self.leftSlot.fitMode = fit;
    self.rightSlot.fitMode = fit;
    [self updateModeButton];
    [self relayout];
}

@end
