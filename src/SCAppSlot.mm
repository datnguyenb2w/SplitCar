#import "common.h"
#import "SCAppSlot.h"

@interface SCAppSlot ()
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) id appViewController;
@property (nonatomic, strong) id application;
@property (nonatomic, strong) id sceneMonitor;
@property (nonatomic, strong) NSTimer *livenessTimer;
@property (nonatomic) int missedLivenessChecks;
@property (nonatomic) BOOL reportedDeath;
@property (nonatomic, strong) UIView *loadingView;
@property (nonatomic) CGRect lastFrame;
@property (nonatomic) CGRect lastLoggedFrame;
@property (nonatomic) BOOL lastLoggedFit;
@property (nonatomic) int currentOrientation;
@property (nonatomic) BOOL tornDown;
@property (nonatomic) BOOL addedToHostedSet;
@property (nonatomic) BOOL launchCompleted;
@property (nonatomic) long long startPid; // NV-04: PID luc bat dau (chi che do thu)
@property (nonatomic, copy) NSString *deathReason;
@end

@implementation SCAppSlot

- (instancetype)initWithBundleIdentifier:(NSString *)bundleID
{
    if ((self = [super init]))
    {
        _bundleID = [bundleID copy];
        _fitScale = 0.75;
        _currentOrientation = 1;
        _containerView = [[UIView alloc] initWithFrame:CGRectZero];
        _containerView.clipsToBounds = YES;
        _containerView.backgroundColor = [UIColor blackColor];
        _containerView.layer.cornerRadius = 10.0;
    }
    return self;
}

- (void)start
{
    id appController = objcInvoke(objc_getClass("SBApplicationController"), @"sharedInstance");
    self.application = objcInvoke_1(appController, @"applicationWithBundleIdentifier:", self.bundleID);
    SCExpect(self.application, @"SBApplication");

    // NV-04 (SC-037): che do Live voi app CHUA chay co the lam SpringBoard crash. Ban thu chi nhan app
    // da co tien trinh; khong tu khoi dong app.
    self.startPid = SCTrialSplitEnabled() ? SCRunningPidOfApp(self.application) : 0;
    if (SCTrialSplitEnabled() && !self.startPid)
        [NSException raise:@"SplitCarAppNotRunning" format:@"hãy mở app trên iPhone trước, về màn hình chính rồi chọn lại"];

    SCLog(@"[slot] tao o cho %@", self.bundleID);
    // SC-034: bat dau canh TRUOC khi khoi tao. Gioi han: neu khoi tao treo DONG BO tren main thread
    // thi bo canh (cung chay tren main thread) khong chay duoc; truong hop do iOS watchdog se kill
    // SpringBoard va bo dem phien bat thuong (SC-026) se ghi nhan.
    [self startLaunchWatchdog];
    [self setupLoadingView];
    [self setupLiveAppView];
}

// SC-034: neu sau 20 giay app van chua khoi dong xong (completion khong ve / treo) thi bao loi
// va giai phong o, khong de vong xoay mai mai.
- (void)startLaunchWatchdog
{
    __weak SCAppSlot *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SCAppSlot *s = weakSelf;
        if (!s || s.tornDown || s.launchCompleted) return;
        SCLog(@"[slot] %@: khoi dong qua 20 giay -> huy o", s.bundleID);
        s.deathReason = @"không khởi động được sau 20 giây";
        [s reportDeath];
    });
}

#pragma mark - Loading view (icon + vong xoay trong luc app khoi dong)

- (void)setupLoadingView
{
    self.loadingView = [[UIView alloc] initWithFrame:CGRectZero];
    self.loadingView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.loadingView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIImage *icon = nil;
    @try
    {
        icon = SCIconForBundle(self.bundleID);
    }
    @catch (NSException *e) {}
    UIImageView *iconView = [[UIImageView alloc] initWithImage:icon];
    iconView.frame = CGRectMake(0, 0, 60, 60);
    iconView.tag = 101;
    [self.loadingView addSubview:iconView];

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = [UIColor whiteColor];
    spinner.tag = 102;
    [spinner startAnimating];
    [self.loadingView addSubview:spinner];

    [self.containerView addSubview:self.loadingView];
}

- (void)removeLoadingView
{
    if (!self.loadingView) return;
    UIView *v = self.loadingView;
    self.loadingView = nil;
    [UIView animateWithDuration:0.25 animations:^{ v.alpha = 0; } completion:^(BOOL f) { [v removeFromSuperview]; }];
}

#pragma mark - Host app scene (dua theo carplay-cast)

- (void)setupLiveAppView
{
    NSString *appIdentifier = self.bundleID;
    [SCHostedBundleIDs() addObject:appIdentifier];
    self.addedToHostedSet = YES;

    id displaySceneManager = objcInvoke(objc_getClass("SBSceneManagerCoordinator"), @"mainDisplaySceneManager");
    SCExpect(displaySceneManager, @"SBMainDisplaySceneManager");

    id sceneLayoutManager = nil;
    @try { sceneLayoutManager = objcInvoke(displaySceneManager, @"_layoutStateManager"); } @catch (NSException *e) {}

    id mainScreenIdentity = objcInvoke(displaySceneManager, @"displayIdentity");
    SCExpect(mainScreenIdentity, @"FBSDisplayIdentity");

    id sceneIdentity = nil;
    if (SCTrialSplitEnabled())
    {
        NSString *why = nil;
        sceneIdentity = SCTrialSceneIdentity(displaySceneManager, self.application, appIdentifier, &why);
        if (!sceneIdentity) [NSException raise:@"SplitCarSceneIdentity" format:@"%@", why];
    }
    else
        sceneIdentity = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(displaySceneManager, NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:"), self.application, YES);
    SCExpect(sceneIdentity, @"FBSSceneIdentity");

    id sceneHandleRequest = objcInvoke_3(objc_getClass("SBApplicationSceneHandleRequest"), @"defaultRequestForApplication:sceneIdentity:displayIdentity:", self.application, sceneIdentity, mainScreenIdentity);
    SCExpect(sceneHandleRequest, @"SBApplicationSceneHandleRequest");

    id sceneHandle = objcInvoke_1(displaySceneManager, @"fetchOrCreateApplicationSceneHandleForRequest:", sceneHandleRequest);
    SCExpect(sceneHandle, @"SBDeviceApplicationSceneHandle");
    if (SCTrialSplitEnabled() && !SCTrialHandleMatches(sceneHandle, appIdentifier))
        [NSException raise:@"SplitCarSceneHandle" format:@"scene không đúng app"];
    SCLog(@"[slot] %@: buoc 1/4 co scene handle", appIdentifier);
    if (SCTrialSplitEnabled()) SCFileLogFlush(50);

    id appSceneEntity = objcInvoke_1([objc_getClass("SBDeviceApplicationSceneEntity") alloc], @"initWithApplicationSceneHandle:", sceneHandle);
    SCExpect(appSceneEntity, @"SBDeviceApplicationSceneEntity");

    self.appViewController = objcInvoke_2([objc_getClass("SBAppViewController") alloc], @"initWithIdentifier:andApplicationSceneEntity:", appIdentifier, appSceneEntity);
    SCExpect(self.appViewController, @"SBAppViewController");

    // NV-04 (SC-037): kiem lai NGAY truoc khi vao Live
    if (SCTrialSplitEnabled() && SCRunningPidOfApp(self.application) != self.startPid)
        [NSException raise:@"SplitCarAppNotRunning" format:@"app vừa bị tắt, hãy mở lại trên iPhone"];
    ((void (*)(id, SEL, BOOL))objc_msgSend)(self.appViewController, NSSelectorFromString(@"setIgnoresOcclusions:"), NO);
    setIvar(self.appViewController, @"_currentMode", @(2));
    objcInvokeV(getIvar(self.appViewController, @"_activationSettings"), @"clearActivationSettings");

    id sceneUpdateTransaction = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(self.appViewController, NSSelectorFromString(@"_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:"), appSceneEntity, YES);
    SCExpect(sceneUpdateTransaction, @"SBApplicationSceneUpdateTransaction");

    NSMutableArray *transactions = getIvar(self.appViewController, @"_activeTransitions");
    __weak SCAppSlot *weakSelf = self;
    __weak id weakTransaction = sceneUpdateTransaction;
    // SC-024 (sua theo Bo): chua xac minh kieu tham so cua completion, nen block KHONG khai bao
    // tham so va khong doc ket qua. Goi block voi tham so thua la an toan ABI tren arm64.
    // NV04-R2 (Codex): moi khoi chay ngoai @try cua setApp phai tu bat ngoai le, khong de thoat ra SpringBoard.
    void (^completion)(void) = ^{
        @try
        {
            SCLog(@"[slot] %@: scene transaction xong", appIdentifier);
            id strongTransaction = weakTransaction;
            if (strongTransaction) [transactions removeObject:strongTransaction];
            SCAppSlot *slot = weakSelf;
            if (!slot || slot.tornDown) return;

            id appProcess = nil;
            @try { appProcess = objcInvoke(getIvar(strongTransaction, @"_processLaunchTransaction"), @"process"); } @catch (NSException *e) {}
            void (^afterLaunch)(void) = ^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [weakSelf finishLaunchWithLayoutManager:sceneLayoutManager];
                });
            };
            if (appProcess && [appProcess respondsToSelector:NSSelectorFromString(@"_executeBlockAfterLaunchCompletes:")])
                objcInvokeV_1(appProcess, @"_executeBlockAfterLaunchCompletes:", afterLaunch);
            else
                afterLaunch();
        }
        @catch (NSException *e) { [weakSelf failLaunch:e.name]; }
    };
    objcInvokeV_1(sceneUpdateTransaction, @"setCompletionBlock:", completion);

    [transactions addObject:sceneUpdateTransaction];
    SCLog(@"[slot] %@: buoc 2/4 bat dau transaction", appIdentifier);
    if (SCTrialSplitEnabled()) SCFileLogFlush(50);
    objcInvokeV(sceneUpdateTransaction, @"begin");
    SCLog(@"[slot] %@: buoc 3/4 tao scene view", appIdentifier);
    if (SCTrialSplitEnabled()) SCFileLogFlush(50);
    objcInvokeV(self.appViewController, @"_createSceneViewController"); // tra ve VC hoac void: goi kieu void, bo qua ket qua (an toan ABI)

    id animationFactory = objcInvoke(objc_getClass("SBApplicationSceneView"), @"defaultDisplayModeAnimationFactory");
    id appView = objcInvoke(self.appViewController, @"appView");
    ((void (*)(id, SEL, long long, id, id))objc_msgSend)(appView, NSSelectorFromString(@"setDisplayMode:animationFactory:completion:"), 4, animationFactory, nil);

    UIView *vcView = [self.appViewController view];
    vcView.backgroundColor = [UIColor clearColor];
    [self.containerView insertSubview:vcView atIndex:0];
    SCLog(@"[slot] %@: buoc 4/4 da gan view len man hinh xe", appIdentifier);
    if (SCTrialSplitEnabled()) SCFileLogFlush(50);

    if (SCHookEnabled(kSCHookPlaceholder))
        [self drawPlaceholderOnMainScreenCounterpart];
}

#pragma mark - NV04-R2: hoan tat khoi dong (chay tu main queue, khong duoc nem ra ngoai)

- (void)finishLaunchWithLayoutManager:(id)sceneLayoutManager
{
    if (self.tornDown || self.reportedDeath) return;
    @try
    {
        NSString *sceneState = @"khong doc duoc"; // chi de ghi log
        @try
        {
            id handle = [self sceneHandle];
            if ([handle respondsToSelector:NSSelectorFromString(@"sceneIfExists")])
                sceneState = objcInvoke(handle, @"sceneIfExists") ? @"co" : @"KHONG CO";
        }
        @catch (NSException *e) {}
        SCLog(@"[slot] %@: app da khoi dong, scene=%@", self.bundleID, sceneState);
        [self removeLoadingView];
        [self attachSceneMonitorWithLayoutManager:sceneLayoutManager];
        [self startLivenessTimer];
        [self layoutInFrame:self.lastFrame force:YES];
        self.launchCompleted = YES; // chi khi moi buoc tren da xong
    }
    @catch (NSException *e) { [self failLaunch:e.name]; }
}

// Bao loi va de cua so don DUNG o nay (reportDeath tu chuyen ve main queue, bo qua neu da teardown)
- (void)failLaunch:(NSString *)name
{
    SCLog(@"[slot] %@: loi khi hoan tat khoi dong: %@", self.bundleID, name);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.tornDown) return;
        if (!self.deathReason) self.deathReason = @"không hiển thị được";
        [self reportDeath];
    });
}

#pragma mark - Phat hien app bi tat (SC-020, SC-027)

- (void)attachSceneMonitorWithLayoutManager:(id)sceneLayoutManager
{
    if (self.sceneMonitor || !sceneLayoutManager || !objc_getClass("FBSceneMonitor")) return;
    @try
    {
        NSString *sceneID = objcInvoke_1(sceneLayoutManager, @"primarySceneIdentifierForBundleIdentifier:", self.bundleID);
        if (!sceneID) return;
        self.sceneMonitor = objcInvoke_1([objc_getClass("FBSceneMonitor") alloc], @"initWithSceneID:", sceneID);
        objcInvokeV_1(self.sceneMonitor, @"setDelegate:", self);
    }
    @catch (NSException *e) { SCLog(@"scene monitor loi: %@", e); self.sceneMonitor = nil; }
}

// FBSceneMonitor delegate: app bi tat / crash
- (void)sceneMonitor:(id)monitor sceneWasDestroyed:(id)scene
{
    SCLog(@"[slot] %@: FBSceneMonitor bao scene da huy", self.bundleID);
    if (!self.deathReason) self.deathReason = @"đã bị tắt";
    [self reportDeath];
}

// Du phong khi FBSceneMonitor khong co / khong bao: moi 3 giay kiem tra scene con ton tai.
// SC-027: moi o toi da MOT timer, giu tham chieu yeu, luon huy trong tearDown.
- (void)startLivenessTimer
{
    if (self.livenessTimer || self.tornDown) return;
    __weak SCAppSlot *weakSelf = self;
    self.livenessTimer = [NSTimer timerWithTimeInterval:3.0 repeats:YES block:^(NSTimer *t) {
        SCAppSlot *s = weakSelf;
        if (!s || s.tornDown) { [t invalidate]; return; }
        id scene = nil;
        @try { scene = objcInvoke([s sceneHandle], @"sceneIfExists"); } @catch (NSException *e) {}
        if (scene) { s.missedLivenessChecks = 0; return; }
        s.missedLivenessChecks++;
        SCLog(@"[slot] %@: khong thay scene (%d lan)", s.bundleID, s.missedLivenessChecks);
        if (s.missedLivenessChecks >= 2)
        {
            if (!s.deathReason) s.deathReason = @"đã bị tắt";
            [s reportDeath];
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.livenessTimer forMode:NSRunLoopCommonModes];
}

- (void)stopLivenessTimer
{
    [self.livenessTimer invalidate];
    self.livenessTimer = nil;
}

- (void)reportDeath
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.tornDown || self.reportedDeath) return;
        self.reportedDeath = YES;
        [self stopLivenessTimer];
        [self.delegate appSlotAppDidDie:self];
    });
}

- (id)sceneHandle
{
    if (!self.appViewController) return nil;
    @try { return objcInvoke(self.appViewController, @"sceneHandle"); }
    @catch (NSException *e) { return nil; }
}

- (void)drawPlaceholderOnMainScreenCounterpart
{
    @try
    {
        id currentSceneHandle = [self sceneHandle];
        if (!currentSceneHandle) return;
        id mainSceneLayoutController = objcInvoke(objc_getClass("SBMainDisplaySceneLayoutViewController"), @"mainDisplaySceneLayoutViewController");
        for (id appSceneLayoutController in objcInvoke(mainSceneLayoutController, @"appViewControllers"))
        {
            id appSceneController = objcInvoke(appSceneLayoutController, @"_applicationSceneViewController");
            id appSceneView = objcInvoke(appSceneController, @"_sceneView");
            if ([objcInvoke(appSceneView, @"sceneHandle") isEqual:currentSceneHandle] &&
                [appSceneView respondsToSelector:NSSelectorFromString(@"sc_drawCarPlayPlaceholder")])
                objcInvokeV(appSceneView, @"sc_drawCarPlayPlaceholder");
        }
    }
    @catch (NSException *e) { SCLog(@"placeholder loi: %@", e); }
}

#pragma mark - Layout

- (void)layoutInFrame:(CGRect)frame
{
    [self layoutInFrame:frame force:NO];
}

- (void)layoutInFrame:(CGRect)frame force:(BOOL)force
{
    if (self.tornDown || CGRectIsEmpty(frame)) return;
    self.lastFrame = frame;
    self.containerView.frame = frame;

    CGFloat w = frame.size.width, h = frame.size.height;
    self.loadingView.frame = CGRectMake(0, 0, w, h);
    [self.loadingView viewWithTag:101].center = CGPointMake(w / 2, h / 2 - 20);
    [self.loadingView viewWithTag:102].center = CGPointMake(w / 2, h / 2 + 35);

    if (!self.appViewController) return;
    UIView *vcView = [self.appViewController view];
    vcView.frame = CGRectMake(0, 0, w, h);

    int orientation = (h >= w * 0.9) ? UIInterfaceOrientationPortrait : UIInterfaceOrientationLandscapeRight;

    CGSize phone = [UIScreen mainScreen].bounds.size;
    CGFloat shortSide = MIN(phone.width, phone.height), longSide = MAX(phone.width, phone.height);

    CGFloat vw, vh, sx, sy;
    if (self.fitMode)
    {
        CGFloat s = self.fitScale > 0.2 ? self.fitScale : 0.75;
        vw = round(w / s); vh = round(h / s);
        sx = sy = s;
    }
    else
    {
        vw = (orientation == UIInterfaceOrientationPortrait) ? shortSide : longSide;
        vh = (orientation == UIInterfaceOrientationPortrait) ? longSide : shortSide;
        sx = w / vw; sy = h / vh;
    }

    // SC-029: chi ghi log khi bo cuc thuc su doi (tranh hang chuc dong moi lan animate)
    BOOL changed = !CGRectEqualToRect(frame, self.lastLoggedFrame) || self.fitMode != self.lastLoggedFit;
    if (changed || force)
    {
        self.lastLoggedFrame = frame;
        self.lastLoggedFit = self.fitMode;
        SCLog(@"[slot] %@: layout o=%@ ao=%.0fx%.0f scale=%.2fx%.2f huong=%d %@", self.bundleID, NSStringFromCGRect(frame), vw, vh, sx, sy, orientation, self.fitMode ? @"vua-khung" : @"keo-gian");
        [self applySceneSize:CGSizeMake(vw, vh) orientation:orientation];
    }

    @try
    {
        id deviceAppVC = getIvar(self.appViewController, @"_deviceAppViewController");
        id sceneView = getIvar(deviceAppVC, @"_sceneView");
        UIView *hosting = getIvar(sceneView, @"_sceneContentContainerView");
        if (hosting)
        {
            hosting.transform = CGAffineTransformIdentity;
            hosting.bounds = CGRectMake(0, 0, vw, vh);
            hosting.center = CGPointMake(w / 2, h / 2);
            hosting.transform = CGAffineTransformMakeScale(sx, sy);
        }
    }
    @catch (NSException *e) { SCLog(@"khong lay duoc hosting view: %@", e); }

    if (force || orientation != self.currentOrientation)
    {
        self.currentOrientation = orientation;
        [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] postNotificationName:SC_ORIENTATION_NOTIFICATION object:self.bundleID userInfo:@{@"orientation": @(orientation)}];
    }
}

- (void)applySceneSize:(CGSize)size orientation:(int)orientation
{
    @try
    {
        id appScene = objcInvoke([self sceneHandle], @"sceneIfExists");
        if (!appScene) return;
        id settings = objcInvoke(appScene, @"mutableSettings");
        if ([settings respondsToSelector:NSSelectorFromString(@"setFrame:")])
            ((void (*)(id, SEL, CGRect))objc_msgSend)(settings, NSSelectorFromString(@"setFrame:"), CGRectMake(0, 0, size.width, size.height));
        if ([settings respondsToSelector:NSSelectorFromString(@"setInterfaceOrientation:")])
            ((void (*)(id, SEL, long long))objc_msgSend)(settings, NSSelectorFromString(@"setInterfaceOrientation:"), orientation);
        ((void (*)(id, SEL, id, id, id))objc_msgSend)(appScene, NSSelectorFromString(@"updateSettings:withTransitionContext:completion:"), settings, nil, nil);
    }
    @catch (NSException *e) { SCLog(@"doi kich thuoc scene loi: %@", e); }
}

#pragma mark - Teardown (SC-017, SC-018: tung buoc doc lap, an toan voi doi tuong dang do)

- (SCStepStatus)tearDown
{
    // 0.2.5-7.3 (Codex 03 3.5): goi lai tra DUNG ket qua lan dau (khong tra Skipped khi lan dau that bai)
    if (self.tornDown) return self.teardownResult;
    self.tornDown = YES;
    self.teardownResult = SCStepThrew; // neu bi ngat giua chung (ngoai le ra ngoai) thi coi nhu loi
    SCLog(@"[slot] giai phong %@", self.bundleID);
    // SC-039 B: theo doi ket qua cac buoc THIET YEU (4: tat Live, 6: dua ve nen, 7: go view)
    BOOL essentialThrew = NO, requested = NO;
    int warnings = 0;

    // 1. Dung moi bo theo doi (phu)
    @try { [self stopLivenessTimer]; } @catch (NSException *e) { warnings++; }
    @try { objcInvokeV(self.sceneMonitor, @"invalidate"); } @catch (NSException *e) { warnings++; }
    self.sceneMonitor = nil;

    // 2. Bo ep huong xoay trong app (phu)
    @try
    {
        [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] postNotificationName:SC_ORIENTATION_NOTIFICATION object:self.bundleID userInfo:@{@"orientation": @(-1)}];
    }
    @catch (NSException *e) { warnings++; }

    // 3. Bo khoi danh sach host TRUOC khi dua ve nen (de hook FBScene khong giu lai)
    @try { if (self.addedToHostedSet) [SCHostedBundleIDs() removeObject:self.bundleID]; } @catch (NSException *e) { warnings++; }

    // 0.2.5-7.3 (Codex 03 3.5): phan biet "khong co scene" voi "truy van loi"
    id currentSceneHandle = nil;
    if (self.appViewController)
    {
        @try { currentSceneHandle = objcInvoke(self.appViewController, @"sceneHandle"); }
        @catch (NSException *e) { essentialThrew = YES; SCLog(@"teardown: doc sceneHandle loi: %@", e.name); }
    }

    // 4. Tat che do hien thi cua view controller (THIET YEU)
    if (self.appViewController)
    {
        @try { ((void (*)(id, SEL, long long))objc_msgSend)(self.appViewController, NSSelectorFromString(@"_setCurrentMode:"), 0); requested = YES; }
        @catch (NSException *e) { essentialThrew = YES; SCLog(@"teardown buoc 4 loi: %@", e.name); }
    }

    // 5. Tra man hinh iPhone ve noi dung song (bo placeholder) (phu)
    if (currentSceneHandle)
    {
        @try
        {
            id mainSceneLayoutController = objcInvoke(objc_getClass("SBMainDisplaySceneLayoutViewController"), @"mainDisplaySceneLayoutViewController");
            for (id appSceneLayoutController in objcInvoke(mainSceneLayoutController, @"appViewControllers"))
            {
                id appSceneController = objcInvoke(appSceneLayoutController, @"_applicationSceneViewController");
                id appSceneView = objcInvoke(appSceneController, @"_sceneView");
                if ([objcInvoke(appSceneView, @"sceneHandle") isEqual:currentSceneHandle])
                    ((void (*)(id, SEL, long long, id, id))objc_msgSend)(appSceneView, NSSelectorFromString(@"setDisplayMode:animationFactory:completion:"), 4, nil, nil);
            }
        }
        @catch (NSException *e) { warnings++; SCLog(@"teardown buoc 5 loi: %@", e.name); }
    }

    // 6. LUON thu dua app ve nen neu no khong dang mo tren iPhone (THIET YEU; chi "da gui yeu cau")
    if (currentSceneHandle)
    {
        @try
        {
            id appScene = objcInvoke(currentSceneHandle, @"sceneIfExists");
            if (appScene)
            {
                id frontmostApp = objcInvoke([UIApplication sharedApplication], @"_accessibilityFrontMostApplication");
                BOOL onMainScreen = frontmostApp && [objcInvoke(frontmostApp, @"bundleIdentifier") isEqualToString:self.bundleID];
                if (!onMainScreen)
                {
                    id settings = objcInvoke(appScene, @"mutableSettings");
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(settings, NSSelectorFromString(@"setBackgrounded:"), YES);
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(settings, NSSelectorFromString(@"setForeground:"), NO);
                    ((void (*)(id, SEL, id, id, id))objc_msgSend)(appScene, NSSelectorFromString(@"updateSettings:withTransitionContext:completion:"), settings, nil, nil);
                    requested = YES;
                    SCLog(@"[slot] %@: da gui yeu cau dua ve nen", self.bundleID);
                }
            }
        }
        @catch (NSException *e) { essentialThrew = YES; SCLog(@"teardown buoc 6 loi: %@", e.name); }
    }

    // 7. Go view (THIET YEU; kiem tra lai sau khi go)
    BOOL viewRemoved = NO;
    @try { [self.containerView removeFromSuperview]; viewRemoved = (self.containerView.superview == nil); }
    @catch (NSException *e) { essentialThrew = YES; SCLog(@"teardown buoc 7 loi: %@", e.name); }

    SCStepStatus st;
    if (essentialThrew) st = SCStepThrew;
    else if (!viewRemoved) st = SCStepUnverified;
    else if (requested) st = SCStepRequested;
    else st = SCStepVerified;
    SCLog(@"[slot] %@: teardown %s, %d canh bao phu", self.bundleID, SCStepStatusName(st), warnings);
    self.teardownResult = st;
    return st;
}

- (void)dealloc
{
    [_livenessTimer invalidate];
}

@end
