#import "common.h"

#pragma mark - SC-029: log co gioi han

void SCLogImpl(NSString *fmt, ...)
{
    static double windowStart = 0;
    static int count = 0, dropped = 0;
    static const int kMaxPerSecond = 20;

    @synchronized ([NSUserDefaults class])
    {
        double now = CFAbsoluteTimeGetCurrent();
        if (now - windowStart >= 1.0)
        {
            if (dropped > 0) NSLog(@"[SplitCar] (bo qua %d dong log trong 1 giay de han che dung luong)", dropped);
            windowStart = now; count = 0; dropped = 0;
        }
        if (++count > kMaxPerSecond) { dropped++; return; }
    }

    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"%@", msg);
}

#pragma mark - SC-025: kiem tra chu ky ham

// Chuan hoa type encoding de so sanh: bo so (offset), bo qualifier (r n N o O R V),
// gop cac kieu so nguyen (q Q i I l L s S -> q) va BOOL (c -> B). Tren arm64 cac kieu
// nguyen nay deu truyen qua thanh ghi x/w, nen gop lai van dung ABI.
NSString *SCNormalizeEncoding(const char *enc)
{
    if (!enc) return @"";
    NSMutableString *out = [NSMutableString string];
    int quote = 0;
    for (const char *p = enc; *p; p++)
    {
        char ch = *p;
        if (ch == '"') { quote = !quote; continue; }   // bo ten class trong @"NSString"
        if (quote) continue;
        if (ch >= '0' && ch <= '9') continue;
        if (strchr("rnNoORV", ch)) continue;
        if (strchr("QiIlLsS", ch)) ch = 'q';
        if (ch == 'c') ch = 'B';
        [out appendFormat:@"%c", ch];
    }
    return out;
}

BOOL SCMethodMatches(NSString *className, NSString *selName, BOOL classMethod, NSArray<NSString *> *expected, NSString **actualOut)
{
    Class cls = objc_getClass(className.UTF8String);
    if (!cls) { if (actualOut) *actualOut = @"(khong co class)"; return NO; }
    Method m = classMethod ? class_getClassMethod(cls, NSSelectorFromString(selName))
                           : class_getInstanceMethod(cls, NSSelectorFromString(selName));
    if (!m) { if (actualOut) *actualOut = @"(khong co method)"; return NO; }
    NSString *norm = SCNormalizeEncoding(method_getTypeEncoding(m));
    if (actualOut) *actualOut = [NSString stringWithFormat:@"%s", method_getTypeEncoding(m) ?: "?"];
    for (NSString *e in expected)
        if ([norm isEqualToString:e]) return YES;
    return NO;
}

#pragma mark - Tu kiem tra API khi khoi dong

typedef struct { const char *cls; const char *sel; BOOL isClass; const char *expect; BOOL core; } SCApiSpec;

// expect: cac chuoi da chuan hoa, cach nhau boi '|'
static const SCApiSpec kSpecs[] = {
    // --- Loi: thieu hoac lech -> khong cho chia doi
    {"SBApplicationController", "sharedInstance", YES, "@@:", YES},
    {"SBApplicationController", "applicationWithBundleIdentifier:", NO, "@@:@", YES},
    {"SBSceneManagerCoordinator", "mainDisplaySceneManager", YES, "@@:", YES},
    {"SBMainDisplaySceneManager", "displayIdentity", NO, "@@:", YES},
    {"SBMainDisplaySceneManager", "_sceneIdentityForApplication:createPrimaryIfRequired:", NO, "@@:@B", YES},
    {"SBMainDisplaySceneManager", "fetchOrCreateApplicationSceneHandleForRequest:", NO, "@@:@", YES},
    {"SBApplicationSceneHandleRequest", "defaultRequestForApplication:sceneIdentity:displayIdentity:", YES, "@@:@@@", YES},
    {"SBDeviceApplicationSceneEntity", "initWithApplicationSceneHandle:", NO, "@@:@", YES},
    {"SBAppViewController", "initWithIdentifier:andApplicationSceneEntity:", NO, "@@:@@", YES},
    {"SBAppViewController", "setIgnoresOcclusions:", NO, "v@:B", YES},
    {"SBAppViewController", "_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:", NO, "@@:@B", YES},
    {"SBAppViewController", "_createSceneViewController", NO, "v@:|@@:", YES},
    {"SBAppViewController", "appView", NO, "@@:", YES},
    {"SBAppViewController", "sceneHandle", NO, "@@:", YES},
    {"SBAppViewController", "_setCurrentMode:", NO, "v@:q", YES},
    {"SBApplicationSceneView", "defaultDisplayModeAnimationFactory", YES, "@@:", YES},
    {"SBApplicationSceneView", "setDisplayMode:animationFactory:completion:", NO, "v@:q@@?", YES},
    {"UIRootSceneWindow", "initWithDisplayConfiguration:", NO, "@@:@", YES},
    {"UIScreen", "_isCarScreen", NO, "B@:", YES},
    // --- Phu: thieu thi chi ghi log, tinh nang lien quan tu tat
    {"SBMainDisplaySceneManager", "_layoutStateManager", NO, "@@:", NO},
    {"FBSceneMonitor", "initWithSceneID:", NO, "@@:@", NO},
    {"SBMainDisplaySceneLayoutViewController", "mainDisplaySceneLayoutViewController", YES, "@@:", NO},
    {"UIImage", "_applicationIconImageForBundleIdentifier:format:scale:", YES, "@@:@qd", NO},
    {"SBApplicationSceneUpdateTransaction", "setCompletionBlock:", NO, "v@:@?", NO},
    {"SBApplicationSceneUpdateTransaction", "begin", NO, "v@:", NO},
    {"CXCallObserver", "calls", NO, "@@:", NO},
};

static NSString *gCoreProblem = nil;
static BOOL gSelfCheckDone = NO;

void SCRunSelfCheck(void)
{
    if (gSelfCheckDone) return;
    gSelfCheckDone = YES;
    int ok = 0, total = 0;
    NSMutableArray *coreFails = [NSMutableArray array];
    NSMutableArray *optFails = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(kSpecs) / sizeof(kSpecs[0]); i++)
    {
        SCApiSpec s = kSpecs[i];
        total++;
        NSString *actual = nil;
        NSArray *expected = [@(s.expect) componentsSeparatedByString:@"|"];
        if (SCMethodMatches(@(s.cls), @(s.sel), s.isClass, expected, &actual)) { ok++; continue; }
        NSString *line = [NSString stringWithFormat:@"%c[%s %s] thuc te %@, mong doi %s", s.isClass ? '+' : '-', s.cls, s.sel, actual, s.expect];
        SCLog(@"TU KIEM %@: %@", s.core ? @"LOI" : @"canh bao", line);
        [(s.core ? coreFails : optFails) addObject:[NSString stringWithFormat:@"%s %s", s.cls, s.sel]];
    }
    SCLog(@"TU KIEM: %d/%d API khop (loi: %lu, phu: %lu)", ok, total, (unsigned long)coreFails.count, (unsigned long)optFails.count);
    if (coreFails.count) gCoreProblem = [coreFails componentsJoinedByString:@"; "];
}

NSString *SCCoreAPIProblem(void)
{
    SCRunSelfCheck();
    return gCoreProblem;
}
