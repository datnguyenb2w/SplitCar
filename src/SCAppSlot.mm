#import "common.h"
#import "SCAppSlot.h"

@interface SCAppSlot ()
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) id appViewController;
@property (nonatomic, strong) id application;
@property (nonatomic, strong) id sceneMonitor;
@property (nonatomic, strong) UIView *loadingView;
@property (nonatomic) CGRect lastFrame;
@property (nonatomic) int currentOrientation;
@property (nonatomic) BOOL tornDown;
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

        id appController = objcInvoke(objc_getClass("SBApplicationController"), @"sharedInstance");
        _application = objcInvoke_1(appController, @"applicationWithBundleIdentifier:", bundleID);
        SCExpect(_application, @"SBApplication");

        SCLog(@"[slot] tao o cho %@", bundleID);
        [self setupLoadingView];
        [self setupLiveAppView];
    }
    return self;
}

#pragma mark - Loading view (icon + vong xoay trong luc app khoi dong)

- (void)setupLoadingView
{
    self.loadingView = [[UIView alloc] initWithFrame:CGRectZero];
    self.loadingView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.loadingView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIImage *icon = ((id (*)(id, SEL, id, int, CGFloat))objc_msgSend)(objc_getClass("UIImage"), NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:"), self.bundleID, 2, [UIScreen mainScreen].scale);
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

    id displaySceneManager = objcInvoke(objc_getClass("SBSceneManagerCoordinator"), @"mainDisplaySceneManager");
    SCExpect(displaySceneManager, @"SBMainDisplaySceneManager");

    id sceneLayoutManager = objcInvoke(displaySceneManager, @"_layoutStateManager");

    id mainScreenIdentity = objcInvoke(displaySceneManager, @"displayIdentity");
    SCExpect(mainScreenIdentity, @"FBSDisplayIdentity");

    id sceneIdentity = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(displaySceneManager, NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:"), self.application, YES);
    SCExpect(sceneIdentity, @"FBSSceneIdentity");

    id sceneHandleRequest = objcInvoke_3(objc_getClass("SBApplicationSceneHandleRequest"), @"defaultRequestForApplication:sceneIdentity:displayIdentity:", self.application, sceneIdentity, mainScreenIdentity);
    SCExpect(sceneHandleRequest, @"SBApplicationSceneHandleRequest");

    id sceneHandle = objcInvoke_1(displaySceneManager, @"fetchOrCreateApplicationSceneHandleForRequest:", sceneHandleRequest);
    SCExpect(sceneHandle, @"SBDeviceApplicationSceneHandle");

    id appSceneEntity = objcInvoke_1([objc_getClass("SBDeviceApplicationSceneEntity") alloc], @"initWithApplicationSceneHandle:", sceneHandle);
    SCExpect(appSceneEntity, @"SBDeviceApplicationSceneEntity");

    self.appViewController = objcInvoke_2([objc_getClass("SBAppViewController") alloc], @"initWithIdentifier:andApplicationSceneEntity:", appIdentifier, appSceneEntity);
    SCExpect(self.appViewController, @"SBAppViewController");

    ((void (*)(id, SEL, BOOL))objc_msgSend)(self.appViewController, NSSelectorFromString(@"setIgnoresOcclusions:"), NO);
    setIvar(self.appViewController, @"_currentMode", @(2));
    objcInvoke(getIvar(self.appViewController, @"_activationSettings"), @"clearActivationSettings");

    id sceneUpdateTransaction = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(self.appViewController, NSSelectorFromString(@"_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:"), appSceneEntity, YES);
    SCExpect(sceneUpdateTransaction, @"SBApplicationSceneUpdateTransaction");

    NSMutableArray *transactions = getIvar(self.appViewController, @"_activeTransitions");
    __weak SCAppSlot *weakSelf = self;
    __weak id weakTransaction = sceneUpdateTransaction;
    void (^completion)(int) = ^(int result) {
        SCLog(@"[slot] %@: scene transaction xong (result=%d)", appIdentifier, result);
        id strongTransaction = weakTransaction;
        if (strongTransaction) [transactions removeObject:strongTransaction];

        id processLaunchTransaction = getIvar(strongTransaction, @"_processLaunchTransaction");
        id appProcess = objcInvoke(processLaunchTransaction, @"process");
        void (^afterLaunch)(void) = ^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                SCAppSlot *s = weakSelf;
                if (!s || s.tornDown) return;
                SCLog(@"[slot] %@: app da khoi dong, scene=%@", s.bundleID, objcInvoke([s sceneHandle], @"sceneIfExists") ? @"co" : @"KHONG CO");
                [s removeLoadingView];
                [s attachSceneMonitorWithLayoutManager:sceneLayoutManager];
                // Ap lai kich thuoc/huong sau khi scene da ton tai
                [s layoutInFrame:s.lastFrame force:YES];
            });
        };
        if (appProcess && [appProcess respondsToSelector:NSSelectorFromString(@"_executeBlockAfterLaunchCompletes:")])
            objcInvoke_1(appProcess, @"_executeBlockAfterLaunchCompletes:", afterLaunch);
        else
            afterLaunch();
    };
    objcInvoke_1(sceneUpdateTransaction, @"setCompletionBlock:", completion);

    [transactions addObject:sceneUpdateTransaction];
    objcInvoke(sceneUpdateTransaction, @"begin");
    objcInvoke(self.appViewController, @"_createSceneViewController");

    id animationFactory = objcInvoke(objc_getClass("SBApplicationSceneView"), @"defaultDisplayModeAnimationFactory");
    id appView = objcInvoke(self.appViewController, @"appView");
    ((void (*)(id, SEL, long long, id, id))objc_msgSend)(appView, NSSelectorFromString(@"setDisplayMode:animationFactory:completion:"), 4, animationFactory, nil);

    UIView *vcView = [self.appViewController view];
    vcView.backgroundColor = [UIColor clearColor];
    [self.containerView insertSubview:vcView atIndex:0];

    // Neu app cung dang mo tren man hinh iPhone -> hien man hinh "dang chay tren xe"
    if (SCHookEnabled(kSCHookPlaceholder))
        [self drawPlaceholderOnMainScreenCounterpart];
}

- (void)attachSceneMonitorWithLayoutManager:(id)sceneLayoutManager
{
    if (self.sceneMonitor || !sceneLayoutManager) return;
    @try
    {
        NSString *sceneID = objcInvoke_1(sceneLayoutManager, @"primarySceneIdentifierForBundleIdentifier:", self.bundleID);
        if (!sceneID) return;
        self.sceneMonitor = objcInvoke_1([objc_getClass("FBSceneMonitor") alloc], @"initWithSceneID:", sceneID);
        objcInvoke_1(self.sceneMonitor, @"setDelegate:", self);
    }
    @catch (NSException *e) { SCLog(@"scene monitor loi: %@", e); }
}

// FBSceneMonitor delegate: app bi tat / crash
- (void)sceneMonitor:(id)monitor sceneWasDestroyed:(id)scene
{
    SCLog(@"%@ da bi tat", self.bundleID);
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate appSlotAppDidDie:self];
    });
}

- (id)sceneHandle
{
    return self.appViewController ? objcInvoke(self.appViewController, @"sceneHandle") : nil;
}

- (void)drawPlaceholderOnMainScreenCounterpart
{
    @try
    {
        id currentSceneHandle = [self sceneHandle];
        id mainSceneLayoutController = objcInvoke(objc_getClass("SBMainDisplaySceneLayoutViewController"), @"mainDisplaySceneLayoutViewController");
        for (id appSceneLayoutController in objcInvoke(mainSceneLayoutController, @"appViewControllers"))
        {
            id appSceneController = objcInvoke(appSceneLayoutController, @"_applicationSceneViewController");
            id appSceneView = objcInvoke(appSceneController, @"_sceneView");
            if ([objcInvoke(appSceneView, @"sceneHandle") isEqual:currentSceneHandle])
                objcInvoke(appSceneView, @"sc_drawCarPlayPlaceholder");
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

    UIView *vcView = [self.appViewController view];
    vcView.frame = CGRectMake(0, 0, w, h);

    // O dung (cao hon rong) -> app chay doc; o ngang -> app chay ngang
    int orientation = (h >= w * 0.9) ? UIInterfaceOrientationPortrait : UIInterfaceOrientationLandscapeRight;

    CGSize phone = [UIScreen mainScreen].bounds.size;
    CGFloat shortSide = MIN(phone.width, phone.height), longSide = MAX(phone.width, phone.height);

    CGFloat vw, vh, sx, sy;
    if (self.fitMode)
    {
        // App duoc bao kich thuoc moi (w/s x h/s) va tu dan trang lai, roi thu nho deu theo ti le s
        CGFloat s = self.fitScale > 0.2 ? self.fitScale : 0.75;
        vw = round(w / s); vh = round(h / s);
        sx = sy = s;
    }
    else
    {
        // Giu kich thuoc man hinh iPhone va keo gian vao o (co the bi meo)
        vw = (orientation == UIInterfaceOrientationPortrait) ? shortSide : longSide;
        vh = (orientation == UIInterfaceOrientationPortrait) ? longSide : shortSide;
        sx = w / vw; sy = h / vh;
    }

    SCLog(@"[slot] %@: layout o=%@ ao=%.0fx%.0f scale=%.2fx%.2f huong=%d %@", self.bundleID, NSStringFromCGRect(frame), vw, vh, sx, sy, orientation, self.fitMode ? @"vua-khung" : @"keo-gian");
    [self applySceneSize:CGSizeMake(vw, vh) orientation:orientation];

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

// Bao cho app biet kich thuoc scene moi (chi co tac dung o che do vua khung)
- (void)applySceneSize:(CGSize)size orientation:(int)orientation
{
    @try
    {
        id appScene = objcInvoke([self sceneHandle], @"sceneIfExists");
        if (!appScene) return;
        id settings = objcInvoke(appScene, @"mutableSettings");
        // Che do keo gian: tra ve kich thuoc man hinh iPhone; vua khung: kich thuoc moi
        if ([settings respondsToSelector:NSSelectorFromString(@"setFrame:")])
            ((void (*)(id, SEL, CGRect))objc_msgSend)(settings, NSSelectorFromString(@"setFrame:"), CGRectMake(0, 0, size.width, size.height));
        if ([settings respondsToSelector:NSSelectorFromString(@"setInterfaceOrientation:")])
            ((void (*)(id, SEL, long long))objc_msgSend)(settings, NSSelectorFromString(@"setInterfaceOrientation:"), orientation);
        ((void (*)(id, SEL, id, id, id))objc_msgSend)(appScene, NSSelectorFromString(@"updateSettings:withTransitionContext:completion:"), settings, nil, nil);
        SCLog(@"[slot] %@: cap nhat scene %.0fx%.0f huong=%d", self.bundleID, size.width, size.height, orientation);
    }
    @catch (NSException *e) { SCLog(@"doi kich thuoc scene loi: %@", e); }
}

#pragma mark - Teardown

- (void)tearDown
{
    if (self.tornDown) return;
    self.tornDown = YES;
    SCLog(@"[slot] giai phong %@", self.bundleID);

    @try { [self.sceneMonitor invalidate]; } @catch (NSException *e) {}
    self.sceneMonitor = nil;

    // Bo ep huong xoay trong app
    [[objc_getClass("NSDistributedNotificationCenter") defaultCenter] postNotificationName:SC_ORIENTATION_NOTIFICATION object:self.bundleID userInfo:@{@"orientation": @(-1)}];

    @try
    {
        id currentSceneHandle = [self sceneHandle];
        ((void (*)(id, SEL, long long))objc_msgSend)(self.appViewController, NSSelectorFromString(@"_setCurrentMode:"), 0);

        // Tra man hinh iPhone ve noi dung song (bo placeholder)
        id mainSceneLayoutController = objcInvoke(objc_getClass("SBMainDisplaySceneLayoutViewController"), @"mainDisplaySceneLayoutViewController");
        for (id appSceneLayoutController in objcInvoke(mainSceneLayoutController, @"appViewControllers"))
        {
            id appSceneController = objcInvoke(appSceneLayoutController, @"_applicationSceneViewController");
            id appSceneView = objcInvoke(appSceneController, @"_sceneView");
            if ([objcInvoke(appSceneView, @"sceneHandle") isEqual:currentSceneHandle])
                ((void (*)(id, SEL, long long, id, id))objc_msgSend)(appSceneView, NSSelectorFromString(@"setDisplayMode:animationFactory:completion:"), 4, nil, nil);
        }

        [SCHostedBundleIDs() removeObject:self.bundleID];

        // Dua app ve nen neu no khong dang mo tren iPhone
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
            }
        }
    }
    @catch (NSException *e) { SCLog(@"teardown loi: %@", e); }

    [SCHostedBundleIDs() removeObject:self.bundleID];
    [self.containerView removeFromSuperview];
}

@end
