#import "common.h"
#import "SCRedact.h"

#pragma mark - SC-029: log co gioi han

void SCLogImpl(NSString *fmt, ...)
{
    // Gioi han TAN SUAT: ~20 dong/giay. Gioi han TONG: 5000 dong moi lan process khoi dong.
    // Luu tru: SplitCar KHONG ghi file; NSLog di vao he thong log cua iOS (dung luong do iOS quan ly va xoay vong).
    static double windowStart = 0;
    static int count = 0, dropped = 0;
    static long total = 0;
    static BOOL capped = NO;
    static const int kMaxPerSecond = 20;
    static const long kMaxPerProcess = 5000;

    @synchronized ([NSUserDefaults class])
    {
        if (capped) return;
        if (++total > kMaxPerProcess)
        {
            capped = YES;
            NSString *note = [NSString stringWithFormat:@"[SplitCar] (da dat gioi han %ld dong log cho lan chay nay; ngung ghi log)", kMaxPerProcess];
            NSLog(@"%@", note);
            SCFileLogWrite(note);
            return;
        }
        double now = CFAbsoluteTimeGetCurrent();
        if (now - windowStart >= 1.0)
        {
            if (dropped > 0)
            {
                NSString *note = [NSString stringWithFormat:@"[SplitCar] (bo qua %d dong log trong 1 giay de han che tan suat)", dropped];
                NSLog(@"%@", note);
                SCFileLogWrite(note);
            }
            windowStart = now; count = 0; dropped = 0;
        }
        if (++count > kMaxPerSecond) { dropped++; total--; return; }
    }

    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"%@", msg);
    SCFileLogWrite(msg); // SC-036: cung dong da qua gioi han tan suat/tong o tren
}

#pragma mark - SC-025: kiem tra chu ky ham

// SC-021/SC-025 (sua theo Bo): chuan hoa CHI bo phan khong anh huong ABI: so offset, qualifier
// (r n N o O R V) va ten class trong @"...". KHONG gop cac kieu so nguyen khac kich thuoc/dau,
// khong gop c voi B. Moi bien the duoc chap nhan phai ghi tuong minh trong danh sach mong doi
// va diem goi phai dung dung kieu cho bien the do.
NSString *SCNormalizeEncoding(const char *enc)
{
    if (!enc) return @"";
    NSMutableString *out = [NSMutableString string];
    int quote = 0;
    for (const char *p = enc; *p; p++)
    {
        char ch = *p;
        if (ch == '"') { quote = !quote; continue; }
        if (quote) continue;
        if (ch >= '0' && ch <= '9') continue;
        if (strchr("rnNoORV", ch)) continue;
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

// kind: 0 = phu (thieu thi tinh nang lien quan tu tat), 1 = loi host app, 2 = loi cua so tren xe
typedef struct { const char *cls; const char *sel; BOOL isClass; const char *expect; int kind; } SCApiSpec;

// expect: chuoi da chuan hoa (khong gop kieu), cac bien the cach nhau boi '|'.
// Bien the duoc liet ke chi khi diem goi truyen/nhan dung kich thuoc do.
static const SCApiSpec kSpecs[] = {
    // --- Cua so tren xe
    {"UIScreen", "_isCarScreen", NO, "B@:", 2},
    // --- Host app
    {"SBApplicationController", "sharedInstance", YES, "@@:", 1},
    {"SBApplicationController", "applicationWithBundleIdentifier:", NO, "@@:@", 1},
    {"SBSceneManagerCoordinator", "mainDisplaySceneManager", YES, "@@:", 1},
    {"SBMainDisplaySceneManager", "displayIdentity", NO, "@@:", 1},
    {"SBMainDisplaySceneManager", "_sceneIdentityForApplication:createPrimaryIfRequired:", NO, "@@:@B", 1},
    {"SBMainDisplaySceneManager", "fetchOrCreateApplicationSceneHandleForRequest:", NO, "@@:@", 1},
    {"SBApplicationSceneHandleRequest", "defaultRequestForApplication:sceneIdentity:displayIdentity:", YES, "@@:@@@", 1},
    {"SBDeviceApplicationSceneEntity", "initWithApplicationSceneHandle:", NO, "@@:@", 1},
    {"SBAppViewController", "initWithIdentifier:andApplicationSceneEntity:", NO, "@@:@@", 1},
    {"SBAppViewController", "setIgnoresOcclusions:", NO, "v@:B", 1},
    {"SBAppViewController", "_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:", NO, "@@:@B", 1},
    {"SBAppViewController", "_createSceneViewController", NO, "v@:|@@:", 1},   // goi kieu void, bo qua ket qua: an toan ca hai
    {"SBAppViewController", "appView", NO, "@@:", 1},
    {"SBAppViewController", "sceneHandle", NO, "@@:", 1},
    {"SBAppViewController", "_setCurrentMode:", NO, "v@:q|v@:Q", 1},           // truyen long long (64 bit)
    {"SBApplicationSceneView", "defaultDisplayModeAnimationFactory", YES, "@@:", 1},
    {"SBApplicationSceneView", "setDisplayMode:animationFactory:completion:", NO, "v@:q@@?|v@:Q@@?", 1}, // truyen long long
    // SC-031: hai ham nay duoc goi bat buoc khi mo app -> la API loi
    {"SBApplicationSceneUpdateTransaction", "setCompletionBlock:", NO, "v@:@?", 1},
    {"SBApplicationSceneUpdateTransaction", "begin", NO, "v@:", 1},
    // --- Phu (moi diem goi deu co kiem tra rieng)
    {"UIRootSceneWindow", "initWithDisplayConfiguration:", NO, "@@:@", 0},     // co cach du phong UIWindow.screen
    {"SBMainDisplaySceneManager", "_layoutStateManager", NO, "@@:", 0},
    {"FBSceneMonitor", "initWithSceneID:", NO, "@@:@", 0},
    {"SBMainDisplaySceneLayoutViewController", "mainDisplaySceneLayoutViewController", YES, "@@:", 0},
    {"UIImage", "_applicationIconImageForBundleIdentifier:format:scale:", YES, "@@:@id", 0}, // truyen int + double
    {"CXCallObserver", "calls", NO, "@@:", 0},
    {"CXCallObserver", "setDelegate:queue:", NO, "v@:@@", 0},
};

static void SCDumpSceneSelectors(void);
static NSString *gHostProblem = nil, *gWindowProblem = nil;
static BOOL gIconAPIOK = NO;
static BOOL gSelfCheckDone = NO;

void SCRunSelfCheck(void)
{
    if (gSelfCheckDone) return;
    gSelfCheckDone = YES;
    int ok = 0, total = 0;
    NSMutableArray *hostFails = [NSMutableArray array], *winFails = [NSMutableArray array], *optFails = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(kSpecs) / sizeof(kSpecs[0]); i++)
    {
        SCApiSpec s = kSpecs[i];
        total++;
        NSString *actual = nil;
        NSArray *expected = [@(s.expect) componentsSeparatedByString:@"|"];
        BOOL match = SCMethodMatches(@(s.cls), @(s.sel), s.isClass, expected, &actual);
        if (match && strcmp(s.sel, "_applicationIconImageForBundleIdentifier:format:scale:") == 0) gIconAPIOK = YES;
        if (match) { ok++; continue; }
        NSString *line = [NSString stringWithFormat:@"%c[%s %s] thuc te %@, mong doi %s", s.isClass ? '+' : '-', s.cls, s.sel, actual, s.expect];
        SCLog(@"TU KIEM %@: %@", s.kind ? @"LOI" : @"canh bao", line);
        NSString *name = [NSString stringWithFormat:@"%s %s", s.cls, s.sel];
        [(s.kind == 2 ? winFails : s.kind == 1 ? hostFails : optFails) addObject:name];
    }
    SCLog(@"TU KIEM: %d/%d API khop (cua so: %lu loi, host: %lu loi, phu: %lu)", ok, total,
          (unsigned long)winFails.count, (unsigned long)hostFails.count, (unsigned long)optFails.count);
    if (winFails.count) gWindowProblem = [winFails componentsJoinedByString:@"; "];
    if (hostFails.count)
    {
        gHostProblem = [hostFails componentsJoinedByString:@"; "];
        SCDumpSceneSelectors(); // SC-038: chi khi thieu API host, mot lan moi lan chay
    }
}

// SC-038 (giai doan chan doan, 0.2.5-6): khi THIEU API host, ghi MOT LAN vao log danh sach ten method
// co chu "scene" hoac "identity" kem chu ky, de chon ham thay the dua tren du lieu that.
// CHI DOC metadata (ten + type encoding), KHONG goi method nao. Toi da 100 dong.
// Ghi thanh MOT khoi duy nhat qua SCFileLogWrite (khong qua gioi han 20 dong/giay cua SCLog, SC-029),
// va mot khoi NSLog.
static void SCDumpSceneSelectors(void)
{
    @try
    {
        static const int kMaxLines = 100;
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        __block int skipped = 0;
        void (^add)(NSString *) = ^(NSString *l) { if ((int)lines.count < kMaxLines) [lines addObject:l]; else skipped++; };

        void (^dumpClass)(Class, NSString *) = ^(Class cls, NSString *label) {
            for (int meta = 1; meta >= 0; meta--)
            {
                unsigned int n = 0;
                Method *ms = class_copyMethodList(meta ? object_getClass(cls) : cls, &n);
                NSMutableArray *found = [NSMutableArray array];
                for (unsigned int i = 0; i < n; i++)
                {
                    NSString *sel = NSStringFromSelector(method_getName(ms[i]));
                    NSString *low = sel.lowercaseString;
                    if ([low containsString:@"scene"] || [low containsString:@"identity"])
                        [found addObject:[NSString stringWithFormat:@"  %c[%@ %@] %s", meta ? '+' : '-', label, sel, method_getTypeEncoding(ms[i]) ?: "?"]];
                }
                free(ms);
                [found sortUsingSelector:@selector(compare:)];
                for (NSString *l in found) add(l);
            }
        };

        // SBMainDisplaySceneManager va cac lop cha (truoc NSObject)
        for (Class c = objc_getClass("SBMainDisplaySceneManager"); c && c != [NSObject class]; c = class_getSuperclass(c))
            dumpClass(c, @(class_getName(c)));
        for (NSString *name in @[@"SBApplication", @"SBApplicationSceneHandleRequest", @"FBSSceneIdentity"])
        {
            Class c = objc_getClass(name.UTF8String);
            if (c) dumpClass(c, name); else add([NSString stringWithFormat:@"  (khong co class %@)", name]);
        }

        NSString *block = [NSString stringWithFormat:@"[SplitCar] CHAN DOAN SC-038: method co 'scene'/'identity' (%lu dong%@; chi doc metadata, khong goi):\n%@",
                           (unsigned long)lines.count, skipped ? [NSString stringWithFormat:@", bo %d dong vi vuot 100", skipped] : @"",
                           [lines componentsJoinedByString:@"\n"]];
        NSLog(@"%@", block);
        SCFileLogWrite(block);
    }
    @catch (NSException *e) { SCLog(@"CHAN DOAN SC-038 loi: %@", e); }
}

NSString *SCCoreAPIProblem(void) { SCRunSelfCheck(); return gHostProblem; }
NSString *SCWindowAPIProblem(void) { SCRunSelfCheck(); return gWindowProblem; }

// SC-031: icon app chi lay khi API icon da duoc xac minh
UIImage *SCIconForBundle(NSString *bundleID)
{
    SCRunSelfCheck();
    if (!gIconAPIOK || !bundleID) return nil;
    @try
    {
        return ((id (*)(id, SEL, id, int, double))objc_msgSend)(objc_getClass("UIImage"), NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:"), bundleID, 2, (double)[UIScreen mainScreen].scale);
    }
    @catch (NSException *e) { return nil; }
}

#pragma mark - SC-038 buoc 1: do kho dinh danh scene (0.2.5-7, sua 0.2.5-7.1)

// CHI DOC va ghi log. Goi ung vien voi createPrimaryIfRequired:NO va doi chieu voi scene THAT cua app.
// SC-038.1: MOI loi goi phu tro deu kiem tra type encoding tren lop that truoc khi goi; khong khop thi
// KHONG goi va ghi "KHONG RO". Kiem tra encoding KHONG phai xac minh ABI/ngu nghia day du (theo Bo).
// SC-038.3: khong ghi mo ta doi tuong tu do (description), chi ghi cac truong can doi chieu.
// Gioi han: tham so NO khong tu chung minh ham khong co tac dung phu; app chua chay van co the con dinh
// danh cu. Ket qua chi de tham khao, KHONG dung de mo khoa chia doi.

// Tra ve YES neu method `sel` cua `o` (instance, hoac class neu o la Class) co encoding chuan hoa = expect
static BOOL SCSigOK(id o, NSString *sel, NSString *expect, NSMutableArray<NSString *> *skips)
{
    if (!o) return NO;
    Method m = class_getInstanceMethod(object_getClass(o), NSSelectorFromString(sel));
    if (!m) { [skips addObject:[NSString stringWithFormat:@"%@ (khong co)", sel]]; return NO; }
    NSString *norm = SCNormalizeEncoding(method_getTypeEncoding(m));
    if ([norm isEqualToString:expect]) return YES;
    [skips addObject:[NSString stringWithFormat:@"%@ (chu ky %s, can %@)", sel, method_getTypeEncoding(m) ?: "?", expect]];
    return NO;
}

static id SCGetObj(id o, NSString *sel, NSMutableArray *skips)
{
    return SCSigOK(o, sel, @"@@:", skips) ? objcInvoke(o, sel) : nil;
}

// SC-038.3 (0.2.5-7.2): chi ghi NSString <= 120 ky tu; khong bao gio ghi mo ta tuy y cua doi tuong
static NSString *SCStr(id o)
{
    if (!o) return @"nil";
    if (![o isKindOfClass:[NSString class]]) return @"<khong phai chuoi>";
    NSString *str = o;
    return str.length > 120 ? @"<qua dai>" : str;
}
static NSString *SCCmp(id a, id b)
{
    if (!a || !b) return @"KHONG RO";
    return [a isEqual:b] ? @"KHOP" : @"LECH";
}

static NSNumber *SCGetPid(id o, NSMutableArray *skips)
{
    return SCSigOK(o, @"pid", @"i@:", skips) ? @(objcInvokeT(o, @"pid", int)) : nil;
}

static void SCDryRunOne(id manager, SEL sel, id app, NSString *label, NSMutableArray<NSString *> *lines)
{
    NSMutableArray *skips = [NSMutableArray array];
    @try
    {
        NSString *bid = SCGetObj(app, @"bundleIdentifier", skips);
        NSString *running = SCSigOK(app, @"isRunning", @"B@:", skips) ? (objcInvokeT(app, @"isRunning", BOOL) ? @"CO" : @"KHONG") : @"KHONG RO";
        NSNumber *pid = SCGetPid(SCGetObj(app, @"processState", skips), skips);
        [lines addObject:[NSString stringWithFormat:@"  [%@] %@ dang chay=%@ co pid=%@", label, SCStr(bid), running, pid ? @"CO" : @"KHONG RO"]];

        id identity = ((id (*)(id, SEL, id, BOOL, id))objc_msgSend)(manager, sel, app, NO, UIWindowSceneSessionRoleApplication);
        if (!identity) { [lines addObject:@"    identity = nil"]; }
        else
        {
            NSString *ident = SCGetObj(identity, @"identifier", skips);
            [lines addObject:[NSString stringWithFormat:@"    identity lop=%s identifier=%@", object_getClassName(identity), SCStr(ident)]];

            id handle = SCSigOK(manager, @"existingSceneHandleForSceneIdentity:", @"@@:@", skips)
                ? objcInvoke_1(manager, @"existingSceneHandleForSceneIdentity:", identity) : nil;
            NSString *hBid = SCGetObj(SCGetObj(handle, @"application", skips), @"bundleIdentifier", skips);
            id scene = SCGetObj(handle, @"sceneIfExists", skips);
            NSString *sIdent = SCGetObj(scene, @"identifier", skips);
            id cp = SCGetObj(scene, @"clientProcess", skips);
            NSString *cpBid = SCGetObj(cp, @"bundleIdentifier", skips);
            NSNumber *cpPid = SCGetPid(cp, skips);
            [lines addObject:[NSString stringWithFormat:@"    handle lop=%s app=%@; scene lop=%s identifier=%@; client=%@ co pid=%@",
                              handle ? object_getClassName(handle) : "nil", SCStr(hBid), scene ? object_getClassName(scene) : "nil",
                              SCStr(sIdent), SCStr(cpBid), cpPid ? @"CO" : @"KHONG RO"]];
            [lines addObject:[NSString stringWithFormat:@"    doi chieu: (1) identifier scene %@ (2) bundle handle %@ (3) bundle client %@ (4) pid %@",
                              SCCmp(ident, sIdent), SCCmp(bid, hBid), SCCmp(bid, cpBid), SCCmp(pid, cpPid)]];
        }
    }
    @catch (NSException *e) { [lines addObject:[NSString stringWithFormat:@"    LOI: %@", e.name]]; }
    if (skips.count) [lines addObject:[NSString stringWithFormat:@"    KHONG RO, khong goi: %@", [skips componentsJoinedByString:@"; "]]];
}

void SCSceneIdentityDryRun(void)
{
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSMutableArray *skips = [NSMutableArray array];
    @try
    {
        // SC-038.1: kiem tra rieng cac phu thuoc cua phep do; mot cai lech -> dung han
        id coord = objc_getClass("SBSceneManagerCoordinator");
        id manager = SCGetObj(coord, @"mainDisplaySceneManager", skips);
        id ctrl = SCGetObj(objc_getClass("SBApplicationController"), @"sharedInstance", skips);
        NSArray *all = SCGetObj(ctrl, @"allApplications", skips);
        SEL sel = NSSelectorFromString(@"sceneIdentityForApplication:createPrimaryIfRequired:sceneSessionRole:");
        BOOL candOK = manager && SCSigOK(manager, NSStringFromSelector(sel), @"@@:@B@", skips);
        [lines addObject:[NSString stringWithFormat:@"  manager lop=%s; ung vien %@", manager ? object_getClassName(manager) : "nil", candOK ? @"khop @@:@B@" : @"KHONG khop / khong co"]];

        if (!manager || !ctrl || ![all isKindOfClass:[NSArray class]] || !candOK)
        {
            [lines addObject:@"  KHONG chay do kho: phu thuoc thieu hoac chu ky khong khop"];
        }
        else
        {
            NSMutableArray *picked = [NSMutableArray array];
            NSMutableArray *labels = [NSMutableArray array];
            id front = SCGetObj([UIApplication sharedApplication], @"_accessibilityFrontMostApplication", skips);
            if (front) { [picked addObject:front]; [labels addObject:@"dang mo tren iPhone"]; }
            else [lines addObject:@"  khong xac dinh duoc app phia truoc"];

            // SC-038.4: dem rieng nhom "dang chay khac" (toi da 2); SC-038.2: dung khi du mau
            int otherRunning = 0;
            id notRunning = nil;
            for (id app in all)
            {
                if (otherRunning >= 2 && notRunning) break;
                if (app == front || !SCSigOK(app, @"isRunning", @"B@:", skips)) continue;
                BOOL r = objcInvokeT(app, @"isRunning", BOOL);
                if (r && otherRunning < 2) { [picked addObject:app]; [labels addObject:@"dang chay khac"]; otherRunning++; }
                else if (!r && !notRunning)
                {
                    NSString *bid = SCGetObj(app, @"bundleIdentifier", skips);
                    if (bid && ![bid hasPrefix:@"com.apple."]) notRunning = app;
                }
            }
            if (notRunning) { [picked addObject:notRunning]; [labels addObject:@"CHUA chay"]; }
            if (!picked.count) [lines addObject:@"  khong tim thay app nao de doi chieu"];
            for (NSUInteger i = 0; i < picked.count; i++)
                SCDryRunOne(manager, sel, picked[i], labels[i], lines);
        }
    }
    @catch (NSException *e) { [lines addObject:[NSString stringWithFormat:@"  LOI: %@", e.name]]; }
    if (skips.count)
    {
        // gop trung lap (isRunning co the lap lai moi app)
        NSOrderedSet *uniq = [NSOrderedSet orderedSetWithArray:skips];
        [lines addObject:[NSString stringWithFormat:@"  KHONG RO, khong goi: %@", [uniq.array componentsJoinedByString:@"; "]]];
    }

    NSString *block = [NSString stringWithFormat:@"[SplitCar] SC-038 DO KHO (chi doc, createPrimaryIfRequired:NO, khong mo khoa, khong yeu cau tao scene (y dinh, chua do); ket qua chi de tham khao):\n%@",
                       [lines componentsJoinedByString:@"\n"]];
    block = SCRedactString(block); // SC-038.3: loc TRUOC ca hai kenh
    NSLog(@"%@", block);
    SCFileLogWrite(block);
}
