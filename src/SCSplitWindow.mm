#import "common.h"
#import "SCSplitWindow.h"
#import "SCAppPicker.h"
#import <time.h>
#import "SCBubbleGeometry.h"
#import "SCDiag.h"
#import "SCTrialLogic.h"
#import <math.h>

static SCSplitWindow *gShared = nil;
static NSUInteger gWindowSeq = 0; // SC-039.3: danh so cua so de dem tao / teardown / dealloc
// 0.2.5-7.3 (Codex 03 3.1 / Bo): da co lan thu gon / an cua so KHONG xac minh duoc -> khong tao them lop phu
// cho toi lan respring sau.
static BOOL gOverlayUnsafe = NO;
// 0.2.5-7.3 (Codex 03 3.5 / Bo): co loi THIET YEU khi don app trong tien trinh nay -> khong xoa co phien SC-026
// cho toi lan respring sau (phien moi khong xoa bang chung cua phien truoc).
static BOOL gUnresolvedEssential = NO;
// 0.2.5-7.4 (Codex 04 / Bo): cua so DANG DUNG; de khoi catch van don duoc neu ngoai le thoat ra giua chung.
// Luon duoc xoa trong @finally cua carPlayConnectedToScreen:.
static SCSplitWindow *gBuilding = nil;

static void SCNoteSlotResult(SCStepStatus st, NSString *where)
{
    if (st == SCStepThrew || st == SCStepUnverified)
    {
        if (!gUnresolvedEssential) SCLog(@"[window] LOI THIET YEU khi don app (%@: %s) -> giu bang chung SC-026 toi lan respring sau", where, SCStepStatusName(st));
        gUnresolvedEssential = YES;
    }
}

static void SCMarkOverlayUnsafe(NSString *why)
{
    if (!gOverlayUnsafe) SCLog(@"[window] LOP PHU KHONG AN TOAN (%@) -> khong tao them cua so tren xe cho toi lan respring sau", why);
    gOverlayUnsafe = YES;
}

// SC-039.1: man hinh xe da XAC NHAN ngat. Tham chieu YEU va so sanh theo CON TRO (khong gui message
// toi doi tuong). SCCarPlayScreen() bo qua cac man hinh nay. Go ra khi: thong bao ket noi co note.object
// dung man hinh do (SCScreenDidConnect). 0.2.5-7.2: nhanh "thay cua so" KHONG con go danh dau.
static NSHashTable *SCDeadScreens(void)
{
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality]; });
    return t;
}

// SC-039 C (0.2.5-7.2): ba trang thai. KHONG RO khi: API cua so khong qua tu kiem tra, khong co selector,
// hoac nem ngoai le. KHONG RO khong bao gio duoc coi la "chac chan khong phai xe".
SCTri SCCarScreenTri(UIScreen *screen)
{
    if (!screen) return SCTriUnknown;
    @try
    {
        if (![screen isKindOfClass:[UIScreen class]]) return SCTriNo;
        if (SCWindowAPIProblem()) return SCTriUnknown;
        if (![screen respondsToSelector:NSSelectorFromString(@"_isCarScreen")]) return SCTriUnknown;
        return objcInvokeT(screen, @"_isCarScreen", BOOL) ? SCTriYes : SCTriNo;
    }
    @catch (NSException *e) { return SCTriUnknown; }
}

BOOL SCIsCarScreen(UIScreen *screen) { return SCCarScreenTri(screen) == SCTriYes; }

BOOL SCIsDeadScreen(UIScreen *screen) { return screen && [SCDeadScreens() containsObject:screen]; }

// 0.2.5-7.4 (fail-closed): man hinh BI NGHI NGO sau thong bao ngat mo ho. Tham chieu yeu, so theo con tro.
// Chi go khi co thong bao ket noi dung object do.
static NSHashTable *SCSuspectScreens(void)
{
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality]; });
    return t;
}
BOOL SCIsSuspectScreen(UIScreen *screen) { return screen && [SCSuspectScreens() containsObject:screen]; }
void SCMarkScreenSuspect(UIScreen *screen)
{
    if (!screen || SCIsSuspectScreen(screen)) return;
    [SCSuspectScreens() addObject:screen];
    SCLog(@"[ket noi] nghi ngo man hinh %p (ngat mo ho)", screen);
}
void SCUnmarkScreenSuspect(UIScreen *screen)
{
    if (!SCIsSuspectScreen(screen)) return;
    [SCSuspectScreens() removeObject:screen];
    SCLog(@"[ket noi] bo nghi ngo man hinh %p (co thong bao ket noi dung man hinh nay)", screen);
}

void SCMarkScreenDisconnected(UIScreen *screen)
{
    if (!screen || SCIsDeadScreen(screen)) return;
    [SCDeadScreens() addObject:screen];
    SCLog(@"[ket noi] danh dau man hinh %p da ngat", screen);
}

void SCScreenDidConnect(UIScreen *screen)
{
    if (!SCIsDeadScreen(screen)) return;
    [SCDeadScreens() removeObject:screen];
    SCLog(@"[ket noi] man hinh %p ket noi lai -> bo danh dau da ngat", screen);
}

UIScreen *SCCarPlayScreen(void)
{
    for (UIScreen *screen in [UIScreen screens])
    {
        if (!SCIsDeadScreen(screen) && SCIsCarScreen(screen))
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

// SC-022: liet ke MOI tweak khac cung dua app len CarPlay (khong dung lai o ket qua dau tien).
// Dopamine nap tweak tu /var/jb/usr/lib/TweakInject; /var/jb/Library/MobileSubstrate/DynamicLibraries tro toi do.
static NSArray<NSString *> *SCOtherCarPlayTweaks(void)
{
    NSMutableOrderedSet *found = [NSMutableOrderedSet orderedSet];
    NSArray *dirs = @[@"/var/jb/usr/lib/TweakInject", @"/var/jb/Library/MobileSubstrate/DynamicLibraries", @"/Library/MobileSubstrate/DynamicLibraries"];
    for (NSString *dir in dirs)
        for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil])
        {
            NSString *l = f.lowercaseString;
            if ([l hasSuffix:@".dylib"] && ([l containsString:@"carbridge"] || [l containsString:@"carplayenable"] || [l containsString:@"sideplay"]))
                [found addObject:f.stringByDeletingPathExtension];
        }
    return found.array;
}

// NV-04: CHI DOC. iOS con bao thiet bi CarPlay ngoai khong (de tim tin hieu rut cap, SC-039). Khong ra quyet dinh.
static NSString *SCExternalCarState(void)
{
    static BOOL ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ok = SCMethodMatches(@"AVExternalDevice", @"currentCarPlayExternalDevice", YES, @[@"@@:"], NULL); });
    if (!ok) return @"khong doc duoc";
    @try { return objcInvoke(objc_getClass("AVExternalDevice"), @"currentCarPlayExternalDevice") ? @"CO" : @"KHONG"; }
    @catch (NSException *e) { return @"khong doc duoc"; }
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
@property (nonatomic) SCBubbleSource bubbleSource;
@property (nonatomic) CGFloat bubbleScale;
@property (nonatomic) CGPoint bubbleInput;
@property (nonatomic) CGPoint panOrigin;
@property (nonatomic) CGPoint panStart;
@property (nonatomic) BOOL panActive;
@property (nonatomic) BOOL expanded;
// SC-039: giu STRONG de so sanh duoc voi note.object khi iOS bao ngat (weak co the da ve nil)
@property (nonatomic, strong) UIScreen *carScreen;
@property (nonatomic) BOOL dryRunDone; // SC-038 do kho: mot lan moi cua so
@property (nonatomic) NSUInteger windowID; // SC-039.3
@property (nonatomic) BOOL ready; // 0.2.5-7.3: da xac minh thu gon
@property (nonatomic) CGRect collapsedFrame; // 0.2.5-7.4: khung bong bong muc tieu, de kiem tra sau khi hien
@property (nonatomic, strong) id callObserver;
@property (nonatomic) BOOL warnedConflicts;
@property (nonatomic, strong) NSTimer *trialTimer; // NV-04: gioi han thoi gian che do thu
@property (nonatomic, copy) NSString *blockedReason; // SC-032/SC-035: khac nil -> khong cho mo chia doi
@end

@implementation SCSplitWindow

+ (instancetype)shared { return gShared; }

// SC-019/SC-028: neu da co cua so cho DUNG man hinh nay thi giu nguyen; man hinh khac (CarPlay
// khoi dong lai, cam lai ma khong co thong bao ngat) thi giai phong cua so cu va dung lai.
+ (void)carPlayConnectedToScreen:(UIScreen *)screen
{
    // SC-032: API tao cua so lech -> khong tao gi tren man hinh xe
    NSString *winProblem = SCWindowAPIProblem();
    if (winProblem)
    {
        SCLog(@"[window] KHONG tao cua so: API cua so khong khop (%@)", winProblem);
        return;
    }
    if (gOverlayUnsafe)
    {
        SCLog(@"[window] KHONG tao cua so: da co lop phu khong xac minh duoc truoc do");
        return;
    }
    if (gShared)
    {
        if (gShared.carScreen == screen && !gShared.window.hidden) return;
        // Muc 4.1 Codex 02: phan biet "thay cua so" voi "ngat vat ly". Chi danh dau man hinh cu da ngat
        // khi do la object KHAC man hinh moi; khong go danh dau o day.
        BOOL other = (gShared.carScreen != screen);
        SCLog(@"[window] thay cua so (%@)", other ? @"man hinh khac" : @"cung man hinh, cua so dang an");
        [self carPlayDisconnectedWithReason:@"thay cua so" markDead:other];
    }
    // 0.2.5-7.4: hai pha. init (dung + thu gon, KHONG hien) -> publish (hien + kiem tra lai sau khi hien).
    // Chi cong bo (gShared) khi CA HAI pha dat. Moi duong loi deu don co kiem tra; gBuilding xoa trong @finally.
    SCSplitWindow *w = nil;
    @try
    {
        w = [[SCSplitWindow alloc] initWithScreen:screen];
        if (w.ready && [w publish]) gShared = w;
        else
        {
            SCLog(@"[window] #%lu KHONG cong bo: chua xac minh thu gon / hien an toan", (unsigned long)w.windowID);
            [w releaseUnpublished];
        }
    }
    @catch (NSException *e)
    {
        SCLog(@"[window] ngoai le khi dung/hien cua so: %@", e.name);
        SCSplitWindow *b = w ?: gBuilding;
        @try { [b releaseUnpublished]; } @catch (NSException *e2) {}
        SCMarkOverlayUnsafe(@"ngoai le khi dung/hien cua so");
        if (gShared == b) gShared = nil;
    }
    @finally
    {
        gBuilding = nil;
    }
}

// SC-039.4: input/local are relative to fullFrame; target/actual are screen points.
static SCBubbleRect SCGeometryRect(CGRect r)
{
    return {r.origin.x, r.origin.y, r.size.width, r.size.height};
}

static BOOL SCStoredCoordinate(id value)
{
    return [value isKindOfClass:[NSNumber class]] &&
        CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID();
}

- (void)readBubblePosition
{
    self.bubbleSource = SCBubbleDefault;
    @try {
        id raw = [self.prefs objectForKey:@"bubbleOrigin"];
        if (!raw) return;
        if ([raw isKindOfClass:[NSArray class]] && [raw count] == 2 &&
            SCStoredCoordinate(raw[0]) && SCStoredCoordinate(raw[1])) {
            self.bubbleOrigin = CGPointMake([raw[0] doubleValue], [raw[1] doubleValue]);
            self.bubbleSource = SCBubbleSaved;
            return;
        }
    } @catch (NSException *e) {}
    SCLog(@"[frame] #%lu invalid preference -> default", (unsigned long)self.windowID);
}

// Only accept a known identity mapping. Do not guess on a rotated or displaced scene.
- (BOOL)bubbleDisplayValid:(CGFloat)scale
{
    UIScreen *screen = self.carScreen;
    UIWindow *w = self.window;
    if (!screen || w.screen != screen || !isfinite(scale) || scale <= 0 ||
        screen.scale != scale || !CGAffineTransformIsIdentity(w.transform)) return NO;
    id<UICoordinateSpace> space = screen.coordinateSpace;
    if (!space) return NO;
    CGRect bounds = space.bounds;
    if (!isfinite(bounds.origin.x) || !isfinite(bounds.origin.y) ||
        !isfinite(bounds.size.width) || !isfinite(bounds.size.height) ||
        CGRectIsEmpty(bounds) || !CGRectContainsRect(bounds, self.fullFrame)) return NO;
    UIWindowScene *scene = w.windowScene;
    if (!scene) return YES; // UIWindow.screen fallback
    id<UICoordinateSpace> from = scene.coordinateSpace;
    if (scene.screen != screen || !from || !CGRectContainsRect(from.bounds, self.fullFrame)) return NO;
    CGPoint p = self.fullFrame.origin;
    CGPoint x = CGPointMake(p.x + 56, p.y), y = CGPointMake(p.x, p.y + 56);
    return CGPointEqualToPoint([from convertPoint:p toCoordinateSpace:space], p) &&
           CGPointEqualToPoint([from convertPoint:x toCoordinateSpace:space], x) &&
           CGPointEqualToPoint([from convertPoint:y toCoordinateSpace:space], y);
}

- (BOOL)placeBubble:(CGPoint)input source:(SCBubbleSource)source
              phase:(NSString *)phase report:(BOOL)report
{
    SCBubblePlacement out = {};
    CGFloat scale = NAN;
    CGRect target = CGRectNull, actual = CGRectNull;
    NSString *reason = @"display";
    BOOL ok = NO;
    @try {
        scale = self.carScreen.scale;
        if (![self bubbleDisplayValid:scale]) return NO;
        reason = @"geometry";
        SCBubblePoint local = {input.x, input.y};
        if (!SCBubblePlace(SCGeometryRect(self.fullFrame), scale, local, source, &out)) return NO;
        if (source == SCBubbleDefault)
            input = CGPointMake(out.requested.x, out.requested.y);
        target = CGRectMake(out.frame.x, out.frame.y, out.frame.width, out.frame.height);
        if (!CGRectContainsRect(self.fullFrame, target)) return NO;
        reason = @"setter/readback";
        self.window.frame = target;
        actual = self.window.frame;
        reason = @"frame";
        if (!CGRectEqualToRect(actual, target) ||
            !SCBubbleMatches(out.frame, SCGeometryRect(actual))) return NO;
        reason = @"display/root";
        if (![self bubbleDisplayValid:scale] || !self.rootView.hidden ||
            (source == SCBubbleDrag && self.window.hidden)) return NO;
        self.collapsedFrame = target;
        self.bubbleScale = scale;
        self.bubbleInput = input;
        self.bubbleOrigin = CGPointMake(out.local.x, out.local.y);
        self.bubbleSource = out.source;
        ok = YES;
        return YES;
    } @finally {
        if (report || !ok) {
            @try {
                NSString *src = source == SCBubbleDrag ? @"drag" :
                    (source == SCBubbleSaved ? @"saved" : @"default");
                SCLog(@"[frame] #%lu %@ %@ s=%.17g base=(%.17g,%.17g) input=(%.17g,%.17g) default=%d local=(%.17g,%.17g) target=(%.17g,%.17g,%.17g,%.17g) actual=(%.17g,%.17g,%.17g,%.17g) %@",
                      (unsigned long)self.windowID, phase, src, scale,
                      self.fullFrame.origin.x, self.fullFrame.origin.y, input.x, input.y,
                      out.source == SCBubbleDefault, out.local.x, out.local.y,
                      target.origin.x, target.origin.y, target.size.width, target.size.height,
                      actual.origin.x, actual.origin.y, actual.size.width, actual.size.height,
                      ok ? @"OK" : reason);
            } @catch (NSException *e) {}
        }
    }
}

// 0.2.5-7.4 (Codex 04 / Bo): hien cua so roi KIEM TRA LAI: dang hien, rootView an, khung dung 56x56 o vi tri bong bong.
// Khong dat -> an co kiem tra, danh dau lop phu khong an toan, khong cong bo.
- (BOOL)publish
{
    @try { self.window.hidden = NO; }
    @catch (NSException *e)
    {
        SCLog(@"[window] #%lu hien cua so loi: %@", (unsigned long)self.windowID, e.name);
        [self hideVerified:@"hien loi"];
        SCMarkOverlayUnsafe(@"hien cua so loi");
        return NO;
    }
    BOOL ok = NO;
    @try {
        CGRect actual = self.window.frame;
        CGRect target = self.collapsedFrame;
        BOOL visible = !self.window.hidden, rootHidden = self.rootView.hidden;
        BOOL display = [self bubbleDisplayValid:self.bubbleScale];
        ok = visible && rootHidden && display && CGRectEqualToRect(actual, target) &&
             SCBubbleMatches(SCGeometryRect(target), SCGeometryRect(actual));
        NSString *src = self.bubbleSource == SCBubbleDefault ? @"default" :
            (self.bubbleSource == SCBubbleDrag ? @"drag" : @"saved");
        SCLog(@"[frame] #%lu publish %@ s=%.17g input=(%.17g,%.17g) local=(%.17g,%.17g) target=(%.17g,%.17g,56,56) actual=(%.17g,%.17g,%.17g,%.17g) visible=%d rootHidden=%d display=%d ok=%d",
              (unsigned long)self.windowID, src, self.bubbleScale,
              self.bubbleInput.x, self.bubbleInput.y, self.bubbleOrigin.x, self.bubbleOrigin.y,
              target.origin.x, target.origin.y,
              actual.origin.x, actual.origin.y, actual.size.width, actual.size.height,
              visible, rootHidden, display, ok);
    } @catch (NSException *e) { ok = NO; }
    if (!ok)
    {
        SCLog(@"[window] #%lu sau khi hien KHONG dung trang thai thu gon", (unsigned long)self.windowID);
        [self hideVerified:@"sau khi hien khong dat"];
        SCMarkOverlayUnsafe(@"sau khi hien khong dat");
        return NO;
    }
    SCLog(@"[window] #%lu san sang (bong bong 56x56, da kiem tra SAU KHI HIEN)", (unsigned long)self.windowID);
    return YES;
}

+ (UIScreen *)attachedCarScreen { return gShared.carScreen; }
+ (NSUInteger)attachedSessionID { return gShared ? gShared.windowID : 0; }
+ (BOOL)attachedShown { return gShared && !gShared.window.hidden; }

// An cua so va KIEM TRA LAI; khong an duoc -> danh dau lop phu khong an toan. Tra ve YES neu da an.
- (BOOL)hideVerified:(NSString *)why
{
    BOOL hidden = NO;
    @try { self.window.hidden = YES; hidden = self.window.hidden; } @catch (NSException *e) {}
    SCLog(@"[window] #%lu %@: %@", (unsigned long)self.windowID, why, hidden ? @"DA AN cua so (da kiem tra)" : @"KHONG AN DUOC cua so");
    if (!hidden) SCMarkOverlayUnsafe(@"khong an duoc cua so");
    return hidden;
}

- (void)releaseUnpublished
{
    SCDiagWindowEnded(self.windowID, "khong cong bo"); // NV-02 (B4)
    [self hideVerified:@"cua so khong cong bo"];
    @try { if (self.callObserver) ((void (*)(id, SEL, id, id))objc_msgSend)(self.callObserver, NSSelectorFromString(@"setDelegate:queue:"), nil, nil); } @catch (NSException *e) {}
    self.callObserver = nil;
    self.carScreen = nil;
}

+ (void)carPlayDisconnected { [self carPlayDisconnectedWithReason:@"khong ro" markDead:YES]; }
+ (void)carPlayDisconnectedWithReason:(NSString *)reason { [self carPlayDisconnectedWithReason:reason markDead:YES]; }

// SC-039: KHONG CHAC da ngat -> chi thu nho (dong app tren xe, ve bong bong), giu cua so va phien ket noi.
// Khong tu mo lai chia doi sau do.
+ (void)carPlayUncertainWithReason:(NSString *)reason
{
    if (!gShared) return;
    SCLog(@"[window] KHONG CHAC da ngat (%@) -> chi thu nho, giu cua so", reason);
    @try { [gShared minimize]; } @catch (NSException *e) { SCLog(@"[window] thu nho loi: %@", e.name); }
}

static void SCLogSteps(NSUInteger wid, const char *what, const SCStep *steps, int n, SCOutcome o)
{
    NSMutableArray *parts = [NSMutableArray array];
    for (int i = 0; i < n; i++)
        [parts addObject:[NSString stringWithFormat:@"%s%s=%s", steps[i].name, steps[i].essential ? "*" : "", SCStepStatusName(steps[i].status)]];
    SCLog(@"[window] #%lu %s: %s [%@] (* = thiet yeu)", (unsigned long)wid, what, SCOutcomeName(o), [parts componentsJoinedByString:@", "]);
}

// SC-039: CHAC CHAN da ngat -> ket thuc phien va giai phong. Goi lap lai khong sao (gShared da nil thi bo qua).
// 0.2.5-7.2 (SC-039 B): moi buoc doc lap, co trang thai rieng; chi xoa co phien (SC-026) khi khong co
// buoc thiet yeu nao Threw/Unverified. Buoc an cua so LUON duoc thu.
+ (void)carPlayDisconnectedWithReason:(NSString *)reason markDead:(BOOL)markDead
{
    if (!gShared)
    {
        SCLog(@"[window] ngat (%@): khong co cua so, bo qua", reason);
        return;
    }
    SCSplitWindow *w = gShared;
    gShared = nil;
    if (markDead) SCMarkScreenDisconnected(w.carScreen); // SC-039.1
    SCLog(@"[window] #%lu (%@) -> BAT DAU teardown", (unsigned long)w.windowID, reason);
    SCDiagWindowEnded(w.windowID, "teardown"); // NV-02 (B1): dung lay mau truoc khi an/go

    [w stopTrialTimer];
    BOOL wasExpanded = w.expanded;
    SCStep steps[5] = {
        {"picker", 0, SCStepVerified}, {"slot trai", 1, SCStepSkipped}, {"slot phai", 1, SCStepSkipped},
        {"CallKit", 0, SCStepVerified}, {"an cua so", 1, SCStepVerified} };
    @try { [w.picker removeFromSuperview]; w.picker = nil; }
    @catch (NSException *e) { steps[0].status = SCStepThrew; }
    w.picker = nil;
    [w tearDownSlotsLeft:&steps[1].status right:&steps[2].status];
    @try { if (w.callObserver) ((void (*)(id, SEL, id, id))objc_msgSend)(w.callObserver, NSSelectorFromString(@"setDelegate:queue:"), nil, nil); }
    @catch (NSException *e) { steps[3].status = SCStepThrew; }
    w.callObserver = nil;
    steps[4].status = [w hideVerified:@"teardown"] ? SCStepVerified : SCStepUnverified;
    w.expanded = NO;
    w.carScreen = nil;

    SCOutcome o = SCSummarizeSteps(steps, 5);
    SCLogSteps(w.windowID, "teardown", steps, 5, o);
    if (SCMayEndSession(wasExpanded, o, gUnresolvedEssential)) SCSessionEnded();
    else if (wasExpanded) SCLog(@"[window] teardown: giu co phien (%@) -> lan khoi dong sau tinh la phien bat thuong (SC-026)",
                               o == SCOutcomeIncomplete ? @"chua hoan tat" : @"con loi thiet yeu truoc do");
}

- (void)dealloc
{
    [_trialTimer invalidate];
    SCLog(@"[window] #%lu dealloc (chi chung minh SCSplitWindow da giai phong, khong phai toan bo UIKit)", (unsigned long)_windowID);
}

- (instancetype)initWithScreen:(UIScreen *)screen
{
    if ((self = [super init]))
    {
        _prefs = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
        _carScreen = screen;
        _windowID = ++gWindowSeq;
        gBuilding = self;
        SCLog(@"[window] #%lu tao tren man hinh %p", (unsigned long)_windowID, screen);
        [self createWindow];
        [self buildUI];
        [self setupCallObserver];
        [self evaluateBlockedState];
        // 0.2.5-7.3/7.4: thu gon (chua hien). Viec hien la pha rieng (publish), co kiem tra lai sau khi hien.
        _ready = [self collapse];
        if (!_ready) SCLog(@"[window] #%lu thu gon khong xac minh duoc -> se khong hien", (unsigned long)_windowID);
    }
    return self;
}

#pragma mark - SC-016: tu thu nho khi co cuoc goi

// NV04-R1 (Codex): che do thu LUON phai nhuong cuoc goi, ke ca khi hookCallMinimize da luu la NO.
static BOOL SCCallGuardOn(void) { return SCTrialGuardCalls(SCTrialSplitEnabled(), SCHookEnabled(kSCHookCallMinimize)); }

- (void)setupCallObserver
{
    if (!SCCallGuardOn()) return;
    Class c = objc_getClass("CXCallObserver");
    if (!c) { SCLog(@"[cuoc goi] khong co CXCallObserver -> khong tu thu nho duoc"); return; }
    @try
    {
        self.callObserver = [[c alloc] init];
        ((void (*)(id, SEL, id, id))objc_msgSend)(self.callObserver, NSSelectorFromString(@"setDelegate:queue:"), self, dispatch_get_main_queue());
        SCLog(@"[cuoc goi] dang theo doi cuoc goi");
    }
    @catch (NSException *e) { SCLog(@"[cuoc goi] loi: %@", e); self.callObserver = nil; }
}

// SC-035: tra ve YES khi CO cuoc goi HOAC KHONG XAC DINH duoc. Chi tra NO khi chac chan khong co,
// hoac chu du an da tat tinh nang nay (hookCallMinimize = NO).
- (BOOL)hasActiveCall
{
    if (!SCCallGuardOn()) return NO;
    if (!self.callObserver) return YES;
    @try
    {
        id calls = objcInvoke(self.callObserver, @"calls");
        // SC-035: calls nil / khong phai mang -> khong xac dinh -> coi nhu dang co cuoc goi
        if (![calls isKindOfClass:[NSArray class]])
        {
            SCLog(@"[cuoc goi] calls = %@ -> khong xac dinh, coi nhu dang co cuoc goi", calls);
            return YES;
        }
        for (id call in (NSArray *)calls)
        {
            if (![call respondsToSelector:NSSelectorFromString(@"hasEnded")]) return YES;
            if (!objcInvokeT(call, @"hasEnded", BOOL)) return YES;
        }
        return NO;
    }
    @catch (NSException *e)
    {
        SCLog(@"[cuoc goi] khong doc duoc trang thai cuoc goi -> coi nhu dang co cuoc goi");
        return YES;
    }
}

// SC-032/SC-035: quyet dinh SOM (ngay khi tao cua so) co cho mo chia doi hay khong
- (void)evaluateBlockedState
{
    NSString *hostProblem = SCCoreAPIProblem();
    if (hostProblem)
        self.blockedReason = [NSString stringWithFormat:@"API iOS khong khop: %@", hostProblem];
    else if (SCCallGuardOn() && !self.callObserver)
        self.blockedReason = @"khong theo doi duoc cuoc goi (CallKit)";

    if (self.blockedReason)
    {
        SCLog(@"[window] CHIA DOI BI KHOA: %@. Bong bong do, khong mo rong.", self.blockedReason);
        self.bubble.backgroundColor = [UIColor colorWithRed:0.75 green:0.12 blue:0.12 alpha:0.95];
        [self.bubble setImage:[UIImage systemImageNamed:@"exclamationmark.triangle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22]] forState:UIControlStateNormal];
    }
    else if (!SCCallGuardOn())
        SCLog(@"[cuoc goi] CANH BAO: chu du an da tat hookCallMinimize -> SplitCar khong tu thu nho khi co cuoc goi");
}

// CXCallObserverDelegate
- (void)callObserver:(id)observer callChanged:(id)call
{
    if (self.expanded && [self hasActiveCall])
    {
        SCLog(@"[cuoc goi] co cuoc goi -> thu nho de lo giao dien cuoc goi cua CarPlay");
        @try { [self minimize]; } @catch (NSException *e) { SCLog(@"[cuoc goi] thu nho loi: %@", e.name); }
    }
}

- (void)createWindow
{
    UIScreen *carScreen = self.carScreen ?: SCCarPlayScreen();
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
    SCDiagWindowBegan(self.window, carScreen, self.windowID); // NV-02: chi doc, TAT mac dinh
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
    // Nut "ve CarPlay" lon, luon o tren cung (SC-016, SC-030)
    UIButton *home = [self dockButtonWithSymbol:@"house.fill" action:@selector(minimize)];
    home.backgroundColor = [UIColor colorWithRed:0.1 green:0.55 blue:0.3 alpha:1];
    home.layer.cornerRadius = 10;

    NSArray *buttons = @[home, self.leftAppButton, self.rightAppButton, swap, ratio, self.modeButton];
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

    [self readBubblePosition];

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

#pragma mark - NV-04: gioi han thoi gian che do thu

// Rut cap khong sinh tin hieu nao khi con cua so (NV-02) -> app co the chay ngam nhieu gio. Che do thu tu thu nho
// sau 10 phut. Dong ho don dieu; timer giu tham chieu yeu, moi lan mo dung mot timer.
- (void)startTrialTimer
{
    [self stopTrialTimer];
    if (!SCTrialSplitEnabled()) return;
    NSTimeInterval began = [NSProcessInfo processInfo].systemUptime;
    __weak SCSplitWindow *weakSelf = self;
    __block NSString *last = SCExternalCarState();
    SCLog(@"[thu] bat dau dem gio, tu thu nho sau %.0f giay; thiet bi CarPlay ngoai: %@", SC_TRIAL_LIMIT_SEC, last);
    self.trialTimer = [NSTimer timerWithTimeInterval:SC_TRIAL_TICK_SEC repeats:YES block:^(NSTimer *t) {
        SCSplitWindow *s = weakSelf;
        if (!s || !s.expanded || s.trialTimer != t) { [t invalidate]; return; }
        NSString *now = SCExternalCarState();
        if (![now isEqualToString:last]) { SCLog(@"[thu] thiet bi CarPlay ngoai: %@ -> %@", last, now); last = now; }
        // NV04-R1: kiem lai moi nhip; co cuoc goi, mat bo theo doi hoac khong ro -> thu nho
        BOOL call = [s hasActiveCall];
        if (!call && !SCTrialExpired([NSProcessInfo processInfo].systemUptime - began)) return;
        SCLog(@"[thu] %@ -> tu thu nho", call ? @"co cuoc goi hoac khong ro trang thai" : @"het gio");
        @try { [s minimize]; } @catch (NSException *e) { SCLog(@"[thu] thu nho loi: %@", e.name); }
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.trialTimer forMode:NSRunLoopCommonModes];
}

- (void)stopTrialTimer
{
    [self.trialTimer invalidate];
    self.trialTimer = nil;
}

#pragma mark - Expand / minimize

- (void)expand
{
    if (self.expanded) return;
    if (self.blockedReason)
    {
        SCLog(@"[window] khong mo chia doi: %@", self.blockedReason);
        // SC-038 (0.2.5-7): do kho, CHI DOC va ghi log. Khong mo khoa, khong tao scene, khong chuyen Live.
        if (!self.dryRunDone && SCCoreAPIProblem() && SCHookEnabled(kSCDiagDryRun))
        {
            self.dryRunDone = YES;
            // SC-038.2 (0.2.5-7.2): do tai noi goi bang dong ho don dieu
            struct timespec t0, t1;
            clock_gettime(CLOCK_MONOTONIC, &t0);
            SCSceneIdentityDryRun();
            clock_gettime(CLOCK_MONOTONIC, &t1);
            double ms = (t1.tv_sec - t0.tv_sec) * 1000.0 + (t1.tv_nsec - t0.tv_nsec) / 1e6;
            SCLog(@"[window] SC-038 do kho: %.1f ms dong bo tren main thread (gom do + ghep khoi + loc + NSLog + GUI tac vu ghi file; KHONG gom ghi file bat dong bo). Moc 100 ms chi la canh bao%@",
                  ms, ms > 100.0 ? @" -> VUOT" : @"");
        }
        return;
    }
    if ([self hasActiveCall])
    {
        SCLog(@"[window] dang co (hoac khong xac dinh duoc) cuoc goi -> khong mo chia doi");
        return;
    }
    SCLog(@"[window] mo chia doi");
    self.expanded = YES;
    SCSessionBegan();
    [self startTrialTimer];
    self.bubble.hidden = YES;
    self.window.frame = self.fullFrame;
    self.rootView.hidden = NO;
    self.rootView.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ self.rootView.alpha = 1; }];

    // SC-025: thieu/lech API loi -> khong host app, bao ro tren man hinh xe
    NSString *problem = SCCoreAPIProblem();
    if (problem)
    {
        [self relayout];
        [self showError:[NSString stringWithFormat:@"Không chia đôi được trên iOS này, thiếu/lệch API: %@", problem]];
        return;
    }

    NSString *left = [self.prefs stringForKey:kSCLeftApp];
    NSString *right = [self.prefs stringForKey:kSCRightApp];
    if (left) [self setApp:left forSide:SCSideLeft];
    if (right) [self setApp:right forSide:SCSideRight];
    [self relayout];

    if (!left && !right) [self pickLeft];

    NSArray *others = SCOtherCarPlayTweaks();
    if (others.count)
    {
        SCLog(@"[window] tweak CarPlay khac dang cai: %@", [others componentsJoinedByString:@", "]);
        NSMutableArray *risky = [NSMutableArray array];
        for (NSString *n in others)
            if (![n.lowercaseString containsString:@"carbridge"]) [risky addObject:n];
        // CarBridge la cau hinh du kien: chi ghi log. SidePlay/CarPlayEnable: canh bao (moi lan mo cua so mot lan).
        if (risky.count && !self.warnedConflicts)
        {
            self.warnedConflicts = YES;
            [self showError:[NSString stringWithFormat:@"Đang cài %@ – nên tắt khi dùng SplitCar để tránh xung đột.", [risky componentsJoinedByString:@", "]]];
        }
    }
}

- (void)minimize { [self collapse]; }

// SC-039 B / Codex 03 3.1: thu gon ve bong bong. Tra ve YES chi khi an rootView VA thu khung 56x56 da KIEM TRA.
// Khong dat -> an han cua so (co kiem tra) de tra man hinh cho CarPlay, va khong tao them lop phu.
- (BOOL)collapse
{
    SCLog(@"[window] thu nho (key window: %d)", self.window.isKeyWindow);
    [self stopTrialTimer];
    BOOL wasExpanded = self.expanded;
    SCStep steps[6] = {
        {"picker", 0, SCStepVerified}, {"slot trai", 1, SCStepSkipped}, {"slot phai", 1, SCStepSkipped},
        {"an rootView", 1, SCStepVerified}, {"khung 56", 1, SCStepVerified}, {"bong bong", 0, SCStepVerified} };
    @try { [self.picker removeFromSuperview]; } @catch (NSException *e) { steps[0].status = SCStepThrew; }
    self.picker = nil;
    [self tearDownSlotsLeft:&steps[1].status right:&steps[2].status];
    @try { self.rootView.hidden = YES; steps[3].status = self.rootView.hidden ? SCStepVerified : SCStepUnverified; }
    @catch (NSException *e) { steps[3].status = SCStepThrew; }
    @try
    {
        self.panActive = NO;
        steps[4].status = [self placeBubble:self.bubbleOrigin source:self.bubbleSource
                                      phase:@"collapse" report:YES] ? SCStepVerified : SCStepUnverified;
    }
    @catch (NSException *e) { steps[4].status = SCStepThrew; }
    @try
    {
        self.bubble.frame = CGRectMake(0, 0, 56, 56);
        self.bubble.hidden = NO;
        [self.window bringSubviewToFront:self.bubble];
    }
    @catch (NSException *e) { steps[5].status = SCStepThrew; }
    BOOL collapsed = (steps[3].status == SCStepVerified && steps[4].status == SCStepVerified);
    if (!collapsed)
    {
        // Lop phu o muc UIWindowLevelAlert+10 co the dang chan CarPlay -> an han, kiem tra, va ngung tao lop phu
        [self hideVerified:@"thu nho khong dat"];
        SCMarkOverlayUnsafe(@"thu nho khong xac minh duoc");
    }
    self.expanded = NO;

    SCOutcome o = SCSummarizeSteps(steps, 6);
    if (wasExpanded || o != SCOutcomeComplete) SCLogSteps(self.windowID, "thu nho", steps, 6, o);
    if (SCMayEndSession(wasExpanded, o, gUnresolvedEssential)) SCSessionEnded();
    else if (wasExpanded) SCLog(@"[window] thu nho: giu co phien (SC-026)");
    return collapsed;
}

- (void)handleBubblePan:(UIPanGestureRecognizer *)pan
{
    if (self != gShared || self.expanded || gOverlayUnsafe) return;
    @try {
        UIGestureRecognizerState state = pan.state;
        if (![self bubbleDisplayValid:self.bubbleScale]) {
            self.panActive = NO;
            [self hideVerified:@"drag display"];
            SCMarkOverlayUnsafe(@"drag display");
            return;
        }
        if (state == UIGestureRecognizerStateBegan) {
            self.panActive = YES;
            self.panOrigin = self.bubbleOrigin;
            self.panStart = [self.window convertPoint:[pan locationInView:self.window]
                                    toCoordinateSpace:self.carScreen.coordinateSpace];
            return;
        }
        if (!self.panActive) return;
        BOOL ended = state == UIGestureRecognizerStateEnded;
        BOOL cancelled = state == UIGestureRecognizerStateCancelled || state == UIGestureRecognizerStateFailed;
        if (ended || cancelled) self.panActive = NO;
        CGPoint input = self.panOrigin;
        if (!cancelled) {
            CGPoint p = [self.window convertPoint:[pan locationInView:self.window]
                                toCoordinateSpace:self.carScreen.coordinateSpace];
            input.x += p.x - self.panStart.x;
            input.y += p.y - self.panStart.y;
        }
        if ([self placeBubble:input source:SCBubbleDrag phase:@"drag" report:(ended || cancelled)]) {
            if (ended) {
                CGPoint pos = self.bubbleOrigin;
                @try { [self.prefs setObject:@[@(pos.x), @(pos.y)] forKey:@"bubbleOrigin"]; }
                @catch (NSException *e) { SCLog(@"[frame] save failed"); }
            }
            return;
        }
    } @catch (NSException *e) {
        SCLog(@"[frame] #%lu drag exception", (unsigned long)self.windowID);
    }
    self.panActive = NO;
    [self hideVerified:@"keo khong dat"];
    SCMarkOverlayUnsafe(@"keo khong xac minh duoc");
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

// SC-039 B (0.2.5-7.2): don TUNG slot doc lap; loi ben trai khong chan ben phai; tham chieu luon duoc xoa.
- (void)tearDownSlotsLeft:(SCStepStatus *)left right:(SCStepStatus *)right
{
    SCStepStatus l = SCStepSkipped, r = SCStepSkipped;
    if (self.leftSlot) { @try { l = [self.leftSlot tearDown]; } @catch (NSException *e) { l = SCStepThrew; SCLog(@"[window] don slot trai loi: %@", e.name); } SCNoteSlotResult(l, @"slot trai"); }
    self.leftSlot = nil;
    if (self.rightSlot) { @try { r = [self.rightSlot tearDown]; } @catch (NSException *e) { r = SCStepThrew; SCLog(@"[window] don slot phai loi: %@", e.name); } SCNoteSlotResult(r, @"slot phai"); }
    self.rightSlot = nil;
    @try { [self updateDockIcons]; } @catch (NSException *e) {}
    if (left) *left = l;
    if (right) *right = r;
}

- (void)tearDownSlots { [self tearDownSlotsLeft:NULL right:NULL]; }

- (SCStepStatus)safeTearDown:(SCAppSlot *)slot
{
    @try { return [slot tearDown]; }
    @catch (NSException *e) { SCLog(@"[window] don %@ loi: %@", slot.bundleID, e.name); return SCStepThrew; }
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

    // NV-04 ban 1: toi da mot app tren xe. Khong doi cai dat da luu.
    if (!SCTrialSlotAllowed(SCTrialSplitEnabled(), other != nil))
    {
        SCLog(@"[thu] ban 1 chi nhan mot app -> bo qua %@", bundleID);
        [self showError:@"bản thử 1 chỉ chạy một app, hãy đổi app ở ô đang dùng"];
        return;
    }

    SCAppSlot *old = (side == SCSideLeft) ? self.leftSlot : self.rightSlot;
    if ([old.bundleID isEqualToString:bundleID]) return;
    SCLog(@"[window] dat %@ cho ben %@", bundleID, side == SCSideLeft ? @"trai" : @"phai");
    if (old) SCNoteSlotResult([self safeTearDown:old], @"doi app");

    if (SCCoreAPIProblem()) return;

    // SC-017: tao doi tuong truoc (an toan), roi moi start (co the loi). Loi thi tearDown CHINH doi tuong do.
    SCAppSlot *slot = [[SCAppSlot alloc] initWithBundleIdentifier:bundleID];
    slot.delegate = self;
    slot.fitMode = [self.prefs boolForKey:kSCFitMode];
    [self.contentView addSubview:slot.containerView];
    @try
    {
        [slot start];
    }
    @catch (NSException *e)
    {
        [self showError:[NSString stringWithFormat:@"%@ — %@", bundleID, e.reason]];
        SCNoteSlotResult([self safeTearDown:slot], @"khoi dong loi");
        slot = nil;
    }

    if (side == SCSideLeft) self.leftSlot = slot; else self.rightSlot = slot;
    [self.prefs setObject:(slot ? bundleID : nil) forKey:(side == SCSideLeft ? kSCLeftApp : kSCRightApp)];
    [self updateDockIcons];
    [self relayout];
}

- (void)appSlotAppDidDie:(SCAppSlot *)slot
{
    if (slot == self.leftSlot || slot == self.rightSlot)
        [self showError:[NSString stringWithFormat:@"%@ %@", slot.bundleID, slot.deathReason ?: @"đã dừng"]];
    if (slot == self.leftSlot) { SCNoteSlotResult([self safeTearDown:slot], @"app chet"); self.leftSlot = nil; }
    if (slot == self.rightSlot) { SCNoteSlotResult([self safeTearDown:slot], @"app chet"); self.rightSlot = nil; }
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
            img = SCIconForBundle(bid);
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
