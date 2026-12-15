#ifndef SC_SC038_CORE_ONLY
#import "common.h"
#import "SCRedact.h"
#endif

// ===== SC-038 NV-03A: loi C thuan (kiem thu: tests/sc038_core_test.c)

// Phan nay la C thuan (hop le ca C va C++), khong dung Foundation/UIKit, de test chay doc lap tren Linux/macOS:
//   cc  -std=c11   -Wall -Wextra -Werror -o /tmp/sc038 tests/sc038_core_test.c && /tmp/sc038
//   c++ -std=c++17 -Wall -Wextra -Werror -x c++ -o /tmp/sc038pp tests/sc038_core_test.c && /tmp/sc038pp
// Test include file nay voi SC_SC038_CORE_ONLY: moi phan Objective-C ben duoi bi loai.
// Quy tac (theo phan bien Codex Issue #7, issuecomment-7736485180):
//  - PID chi hop le khi la so nguyen DUONG (<= INT_MAX); 0, am, thieu getter/sai ABI, nil -> KHONG RO.
//    PID khong bao gio la bang chung duy nhat.
//  - Chuoi chi dem khi khac rong; thieu/rong -> KHONG RO (khong bao gio KHOP vi hai chuoi rong).
//  - Loai trung bang bundle hop le (khong theo con tro). Toi da 2 app khac co tien trinh.
//  - Mau am chi khi: khong phai com.apple.*, processState nil VA nguon doc lap thu hai
//    (danh sach app dang chay cua SBApplicationController) xac nhan khong co. Thieu nguon -> khong chon.
//  - Ket luan khoi: SAI > BAT THUONG > MO HO > DU. DU chi trong pham vi khoi nay.

#include <limits.h>
#include <string.h>

#define SC38_MAX_OTHER   2
#define SC38_SCAN_MAX    400   // so app duyet toi da moi lan do (gioi han chi phi tren main thread)
#define SC38_BID_MAX     256   // do dai chuoi toi da (gom ky tu ket thuc)
#define SC38_MAX_SAMPLES 4     // 1 phia truoc + 2 khac + 1 am

typedef enum { SC38_PID_UNKNOWN = 0, SC38_PID_NONE = 1, SC38_PID_OK = 2 } SC38PidState;
typedef enum { SC38_TRI_UNKNOWN = 0, SC38_TRI_NO = 1, SC38_TRI_YES = 2 } SC38Tri;
typedef enum { SC38_CMP_UNKNOWN = 0, SC38_CMP_MATCH = 1, SC38_CMP_MISMATCH = 2 } SC38Cmp;
typedef enum { SC38_ROLE_FRONT = 0, SC38_ROLE_OTHER = 1, SC38_ROLE_NEG = 2 } SC38Role;
typedef enum { SC38_MULTI_UNKNOWN = 0, SC38_MULTI_ONE = 1, SC38_MULTI_MANY = 2, SC38_MULTI_ZERO = 3 } SC38Multi;
typedef enum { SC38_PICK_NONE = 0, SC38_PICK_OTHER = 1, SC38_PICK_NEG = 2 } SC38Pick;
typedef enum
{
    SC38_S_OK = 0,       // mau duong: du 4 truong KHOP, on dinh, 1 scene
    SC38_S_LECH = 1,     // mau duong on dinh, co truong LECH xac thuc
    SC38_S_UNCLEAR = 2,  // mau duong thieu bang chung
    SC38_S_ANOMALY = 3,  // dau hieu phat sinh tien trinh/scene ngoai du kien
    SC38_N_NIL = 4,      // mau am: identity nil
    SC38_N_OLD = 5,      // mau am: tra ve danh tinh (cu) dung kieu
    SC38_N_UNCLEAR = 6   // mau am: thieu bang chung
} SC38Outcome;
typedef enum { SC38_V_DU = 0, SC38_V_MOHO = 1, SC38_V_SAI = 2, SC38_V_BATTHUONG = 3 } SC38Verdict;

static inline int SC38PidValid(long long pid) { return pid > 0 && pid <= (long long)INT_MAX; }

static inline SC38Cmp SC38CmpPid(long long a, long long b)
{
    if (!SC38PidValid(a) || !SC38PidValid(b)) return SC38_CMP_UNKNOWN;
    return a == b ? SC38_CMP_MATCH : SC38_CMP_MISMATCH;
}

// Do dai chuoi neu hop le (1..SC38_BID_MAX-1), nguoc lai 0
static inline size_t SC38StrLenOK(const char *s)
{
    if (!s) return 0;
    size_t n = 0;
    while (n < SC38_BID_MAX && s[n]) n++;
    return (n == 0 || n >= SC38_BID_MAX) ? 0 : n;
}

static inline SC38Cmp SC38CmpStr(const char *a, const char *b)
{
    if (!SC38StrLenOK(a) || !SC38StrLenOK(b)) return SC38_CMP_UNKNOWN;
    return strcmp(a, b) == 0 ? SC38_CMP_MATCH : SC38_CMP_MISMATCH;
}

typedef struct
{
    const char *bundle;     // UTF-8, co the NULL
    SC38PidState pid;       // theo quy tac PID o tren
    SC38Tri inRunningList;  // nguon doc lap thu hai
    int isApple;            // bundle bat dau bang com.apple.
} SC38AppRec;

typedef struct
{
    int haveFront;
    char frontBid[SC38_BID_MAX];
    int nOther;
    char otherBid[SC38_MAX_OTHER][SC38_BID_MAX];
    int haveNeg;
    char negBid[SC38_BID_MAX];
    int scanned, truncated;
    int rejNoBundle, rejDup, rejPidUnknown, negNoEvidence;
} SC38Plan;

static inline void SC38CopyBid(char *dst, const char *src)
{
    size_t n = SC38StrLenOK(src);
    memcpy(dst, src, n);
    dst[n] = 0;
}

// App phia truoc chi duoc nhan khi bundle hop le VA co PID hop le (nguon: getter app phia truoc, doc lap voi vong duyet)
static inline void SC38PlanInit(SC38Plan *p, const char *frontBundle, SC38PidState frontPid)
{
    memset(p, 0, sizeof(*p));
    if (SC38StrLenOK(frontBundle) && frontPid == SC38_PID_OK)
    {
        p->haveFront = 1;
        SC38CopyBid(p->frontBid, frontBundle);
    }
}

static inline int SC38PlanDone(const SC38Plan *p) { return p->nOther >= SC38_MAX_OTHER && p->haveNeg; }

// YES = dung duyet. Danh dau truncated neu dung vi cham gioi han ma chua du mau.
static inline int SC38PlanShouldStop(SC38Plan *p)
{
    if (SC38PlanDone(p)) return 1;
    if (p->scanned >= SC38_SCAN_MAX) { p->truncated = 1; return 1; }
    return 0;
}

static inline int SC38PlanHas(const SC38Plan *p, const char *bid)
{
    if (p->haveFront && strcmp(p->frontBid, bid) == 0) return 1;
    for (int i = 0; i < p->nOther; i++) if (strcmp(p->otherBid[i], bid) == 0) return 1;
    if (p->haveNeg && strcmp(p->negBid, bid) == 0) return 1;
    return 0;
}

static inline SC38Pick SC38PlanFeed(SC38Plan *p, const SC38AppRec *r)
{
    if (SC38PlanShouldStop(p)) return SC38_PICK_NONE;
    p->scanned++;
    if (!SC38StrLenOK(r->bundle)) { p->rejNoBundle++; return SC38_PICK_NONE; }
    if (SC38PlanHas(p, r->bundle)) { p->rejDup++; return SC38_PICK_NONE; }
    if (r->pid == SC38_PID_OK)
    {
        if (p->nOther >= SC38_MAX_OTHER) return SC38_PICK_NONE;
        SC38CopyBid(p->otherBid[p->nOther++], r->bundle);
        return SC38_PICK_OTHER;
    }
    if (r->pid == SC38_PID_NONE)
    {
        if (p->haveNeg || r->isApple) return SC38_PICK_NONE;
        if (r->inRunningList != SC38_TRI_NO) { p->negNoEvidence++; return SC38_PICK_NONE; }
        p->haveNeg = 1;
        SC38CopyBid(p->negBid, r->bundle);
        return SC38_PICK_NEG;
    }
    p->rejPidUnknown++;
    return SC38_PICK_NONE;
}

typedef struct
{
    SC38Role role;
    int threw;              // ngoai le trong luc do mau
    int identityPresent;    // ung vien tra ve khac nil
    int identityTyped;      // dung lop FBSSceneIdentity
    SC38Cmp f[4];           // (1) identifier scene (2) bundle handle (3) bundle client (4) pid client
    int pidStable;          // duong: PID truoc == sau va hop le; am: van khong co tien trinh sau phep goi
    SC38Multi multi;        // so scene cua app (chi mau duong)
    int liveScene;          // am: tim thay scene co tien trinh client hop le (bat thuong)
} SC38Sample;

static inline SC38Outcome SC38Classify(const SC38Sample *s)
{
    if (s->role == SC38_ROLE_NEG)
    {
        if (s->threw) return SC38_N_UNCLEAR;
        if (!s->pidStable || s->liveScene) return SC38_S_ANOMALY;
        if (!s->identityPresent) return SC38_N_NIL;
        if (!s->identityTyped) return SC38_N_UNCLEAR;
        return SC38_N_OLD;
    }
    if (s->threw || !s->pidStable || !s->identityPresent || !s->identityTyped) return SC38_S_UNCLEAR;
    for (int i = 0; i < 4; i++) if (s->f[i] == SC38_CMP_MISMATCH) return SC38_S_LECH;
    for (int i = 0; i < 4; i++) if (s->f[i] != SC38_CMP_MATCH) return SC38_S_UNCLEAR;
    if (s->multi != SC38_MULTI_ONE) return SC38_S_UNCLEAR;
    return SC38_S_OK;
}

// Co dau hieu: bit 0 thieu app phia truoc, 1 thieu mau am, 2 co mau KHONG RO, 3 co LECH, 4 bat thuong, 5 cat vi gioi han
enum { SC38F_NO_FRONT = 1, SC38F_NO_NEG = 2, SC38F_UNCLEAR = 4, SC38F_LECH = 8, SC38F_ANOMALY = 16, SC38F_TRUNC = 32 };

static inline SC38Verdict SC38BlockVerdict(const SC38Sample *s, int n, int truncated, unsigned *flagsOut)
{
    unsigned fl = 0;
    int frontOK = 0, negOK = 0;
    for (int i = 0; i < n; i++)
    {
        SC38Outcome o = SC38Classify(&s[i]);
        if (o == SC38_S_LECH) fl |= SC38F_LECH;
        else if (o == SC38_S_ANOMALY) fl |= SC38F_ANOMALY;
        else if (o == SC38_S_UNCLEAR || o == SC38_N_UNCLEAR) fl |= SC38F_UNCLEAR;
        if (s[i].role == SC38_ROLE_FRONT && o == SC38_S_OK) frontOK++;
        if (s[i].role == SC38_ROLE_NEG && (o == SC38_N_NIL || o == SC38_N_OLD)) negOK++;
    }
    int haveFront = 0, haveNeg = 0;
    for (int i = 0; i < n; i++) { if (s[i].role == SC38_ROLE_FRONT) haveFront++; if (s[i].role == SC38_ROLE_NEG) haveNeg++; }
    if (haveFront != 1) fl |= SC38F_NO_FRONT;
    if (haveNeg != 1) fl |= SC38F_NO_NEG;
    if (truncated) fl |= SC38F_TRUNC;
    if (flagsOut) *flagsOut = fl;
    if (fl & SC38F_LECH) return SC38_V_SAI;
    if (fl & SC38F_ANOMALY) return SC38_V_BATTHUONG;
    if ((fl & (SC38F_NO_FRONT | SC38F_NO_NEG | SC38F_UNCLEAR)) || frontOK != 1 || negOK != 1) return SC38_V_MOHO;
    return SC38_V_DU;
}

static inline const char *SC38VerdictName(SC38Verdict v)
{
    switch (v)
    {
        case SC38_V_DU: return "DU (chi trong khoi nay, scene hien huu, tham so NO)";
        case SC38_V_SAI: return "SAI";
        case SC38_V_BATTHUONG: return "BAT THUONG (dung, bao lai)";
        default: return "MO HO";
    }
}

static inline const char *SC38OutcomeName(SC38Outcome o)
{
    switch (o)
    {
        case SC38_S_OK: return "KHOP DU";
        case SC38_S_LECH: return "LECH";
        case SC38_S_UNCLEAR: return "KHONG RO";
        case SC38_S_ANOMALY: return "BAT THUONG";
        case SC38_N_NIL: return "am: identity nil";
        case SC38_N_OLD: return "am: co danh tinh (cu)";
        default: return "am: KHONG RO";
    }
}

static inline const char *SC38CmpName(SC38Cmp c)
{
    return c == SC38_CMP_MATCH ? "KHOP" : c == SC38_CMP_MISMATCH ? "LECH" : "KHONG RO";
}


#ifndef SC_SC038_CORE_ONLY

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
// NV-03A (0.2.5-10): giu tran 100 dong nhung (1) dong ung vien sceneIdentityForApplication:createPrimaryIfRequired:...
// luon co mat, (2) danh toi da 15 dong cho method chua "running"/"process" cua SBApplication va
// SBApplicationController, (3) phan con lai cho scene/identity nhu cu. Ghi ro so dong bo cua tung nhom.
// Ghi thanh MOT khoi duy nhat qua SCFileLogWrite (khong qua gioi han 20 dong/giay cua SCLog, SC-029),
// va mot khoi NSLog.
static void SCDumpSceneSelectors(void)
{
    @try
    {
        static const int kMaxLines = 100;
        static const int kMaxProcLines = 15;
        NSMutableArray<NSString *> *cand = [NSMutableArray array], *proc = [NSMutableArray array], *rest = [NSMutableArray array];

        void (^dumpClass)(Class, NSString *, BOOL) = ^(Class cls, NSString *label, BOOL wantProc) {
            for (int meta = 1; meta >= 0; meta--)
            {
                unsigned int n = 0;
                Method *ms = class_copyMethodList(meta ? object_getClass(cls) : cls, &n);
                NSMutableArray *found = [NSMutableArray array], *foundProc = [NSMutableArray array];
                for (unsigned int i = 0; i < n; i++)
                {
                    NSString *sel = NSStringFromSelector(method_getName(ms[i]));
                    NSString *low = sel.lowercaseString;
                    NSString *line = [NSString stringWithFormat:@"  %c[%@ %@] %s", meta ? '+' : '-', label, sel, method_getTypeEncoding(ms[i]) ?: "?"];
                    if ([sel hasPrefix:@"sceneIdentityForApplication:createPrimaryIfRequired:"] || [sel hasPrefix:@"_sceneIdentityForApplication:createPrimaryIfRequired:"])
                        [cand addObject:line];
                    else if ([low containsString:@"scene"] || [low containsString:@"identity"])
                        [found addObject:line];
                    else if (wantProc && ([low containsString:@"running"] || [low containsString:@"process"]))
                        [foundProc addObject:line];
                }
                free(ms);
                [found sortUsingSelector:@selector(compare:)];
                [foundProc sortUsingSelector:@selector(compare:)];
                [rest addObjectsFromArray:found];
                [proc addObjectsFromArray:foundProc];
            }
        };

        // SBMainDisplaySceneManager va cac lop cha (truoc NSObject)
        for (Class c = objc_getClass("SBMainDisplaySceneManager"); c && c != [NSObject class]; c = class_getSuperclass(c))
            dumpClass(c, @(class_getName(c)), NO);
        for (NSString *name in @[@"SBApplication", @"SBApplicationController", @"SBApplicationSceneHandleRequest", @"FBSSceneIdentity"])
        {
            Class c = objc_getClass(name.UTF8String);
            BOOL wantProc = [name isEqualToString:@"SBApplication"] || [name isEqualToString:@"SBApplicationController"];
            if (c) dumpClass(c, name, wantProc); else [rest addObject:[NSString stringWithFormat:@"  (khong co class %@)", name]];
        }

        NSMutableArray<NSString *> *lines = [NSMutableArray arrayWithArray:cand];
        int procShown = (int)MIN((NSUInteger)kMaxProcLines, proc.count);
        if (procShown) [lines addObject:@"  -- running/process (SBApplication, SBApplicationController):"];
        [lines addObjectsFromArray:[proc subarrayWithRange:NSMakeRange(0, procShown)]];
        if (rest.count) [lines addObject:@"  -- scene/identity:"];
        int room = kMaxLines - (int)lines.count;
        int restShown = room > 0 ? (int)MIN((NSUInteger)room, rest.count) : 0;
        [lines addObjectsFromArray:[rest subarrayWithRange:NSMakeRange(0, restShown)]];
        int skipProc = (int)proc.count - procShown, skipRest = (int)rest.count - restShown;

        NSString *block = [NSString stringWithFormat:@"[SplitCar] CHAN DOAN SC-038: method co 'scene'/'identity' (+ 'running'/'process' cua SBApplication*) (%lu dong; ung vien %lu dong luon giu; bo %d dong scene/identity, %d dong running/process vi vuot tran; chi doc metadata, khong goi):\n%@",
                           (unsigned long)lines.count, (unsigned long)cand.count, skipRest, skipProc,
                           [lines componentsJoinedByString:@"\n"]];
        NSLog(@"%@", block);
        SCFileLogWrite(block);
    }
    @catch (NSException *e) { SCLog(@"CHAN DOAN SC-038 loi: %@", e.name); }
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

#pragma mark - SC-038 buoc 1: do kho dinh danh scene (0.2.5-7, sua 0.2.5-7.1; NV-03A 0.2.5-10)

// CHI DOC va ghi log. Goi ung vien voi createPrimaryIfRequired:NO va doi chieu voi scene THAT cua app.
// SC-038.1: MOI loi goi phu tro deu kiem tra type encoding tren lop that truoc khi goi; khong khop thi
// KHONG goi va ghi "KHONG RO". Kiem tra encoding KHONG phai xac minh ABI/ngu nghia day du (theo Bo).
// SC-038.3: khong ghi mo ta doi tuong tu do (description), khong ghi PID tho, khong liet ke danh sach app.
// NV-03A: chon mau theo loi C thuan o tren (PID duong, loai trung theo bundle, mau am co nguon doc lap).
// Gioi han: tham so NO khong tu chung minh ham khong co tac dung phu; app chua chay van co the con dinh
// danh cu. Ket qua chi de tham khao, KHONG dung de mo khoa chia doi, KHONG suy ra goi YES an toan.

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

// NV-03A: chuoi hop le = NSString, khac rong, ngan hon SC38_BID_MAX byte UTF-8; nguoc lai nil
static NSString *SC38Str(id o)
{
    if (![o isKindOfClass:[NSString class]]) return nil;
    NSString *s = o;
    const char *u = s.UTF8String;
    return SC38StrLenOK(u) ? s : nil;
}

// SC-038.3: chi ghi chuoi da kiem; khong bao gio ghi mo ta tuy y cua doi tuong
static NSString *SCStr(id o)
{
    if (!o) return @"nil";
    NSString *s = SC38Str(o);
    return s ?: @"<khong hop le>";
}

// PID cua mot doi tuong co getter `pid` (i@:). Chi nhan so nguyen duong.
static long long SC38PidOfProcess(id proc, NSMutableArray *skips)
{
    if (!proc || !SCSigOK(proc, @"pid", @"i@:", skips)) return 0;
    int pid = objcInvokeT(proc, @"pid", int);
    return SC38PidValid(pid) ? pid : 0;
}

// Trang thai tien trinh cua SBApplication qua processState -> pid (thay cho isRunning, khong co tren iOS 16.7.10)
static SC38PidState SC38PidOfApp(id app, long long *pidOut, NSMutableArray *skips)
{
    if (pidOut) *pidOut = 0;
    if (!app || !SCSigOK(app, @"processState", @"@@:", skips)) return SC38_PID_UNKNOWN;
    id ps = objcInvoke(app, @"processState");
    if (!ps) return SC38_PID_NONE; // chi la mot nguon; khong tu suy thanh "chua chay"
    long long pid = SC38PidOfProcess(ps, skips);
    if (!pid) return SC38_PID_UNKNOWN;
    if (pidOut) *pidOut = pid;
    return SC38_PID_OK;
}

// Nguon doc lap thu hai cho mau am: bundle cua cac app dang chay theo SBApplicationController.
// Bat ky phan tu nao khong doc duoc bundle -> ca danh sach KHONG RO (nil).
static NSSet<NSString *> *SC38RunningBundles(id ctrl, NSMutableArray *skips)
{
    if (!ctrl || !SCSigOK(ctrl, @"runningApplications", @"@@:", skips)) return nil;
    id list = objcInvoke(ctrl, @"runningApplications");
    if (![list isKindOfClass:[NSArray class]] && ![list isKindOfClass:[NSSet class]]) return nil;
    NSMutableSet *out = [NSMutableSet set];
    int seen = 0;
    for (id a in (id<NSFastEnumeration>)list)
    {
        if (++seen > SC38_SCAN_MAX) return nil;
        NSString *b = SC38Str(SCGetObj(a, @"bundleIdentifier", skips));
        if (!b) return nil;
        [out addObject:b];
    }
    return out;
}

// So scene (cua manager) co tien trinh client mang bundle `bid`. Co scene khong doc duoc bundle -> KHONG RO.
static SC38Multi SC38SceneCount(id manager, NSString *bid, NSMutableArray *skips)
{
    if (!SCSigOK(manager, @"allScenes", @"@@:", skips)) return SC38_MULTI_UNKNOWN;
    id all = objcInvoke(manager, @"allScenes");
    if (![all isKindOfClass:[NSArray class]] && ![all isKindOfClass:[NSSet class]]) return SC38_MULTI_UNKNOWN;
    int n = 0, seen = 0;
    for (id sc in (id<NSFastEnumeration>)all)
    {
        if (++seen > 200) return SC38_MULTI_UNKNOWN;
        NSString *cb = SC38Str(SCGetObj(SCGetObj(sc, @"clientProcess", skips), @"bundleIdentifier", skips));
        if (!cb) return SC38_MULTI_UNKNOWN;
        if ([cb isEqualToString:bid]) n++;
    }
    return n == 0 ? SC38_MULTI_ZERO : n == 1 ? SC38_MULTI_ONE : SC38_MULTI_MANY;
}

static SC38Sample SC38MeasureOne(id manager, SEL sel, id app, NSString *bid, SC38Role role, NSMutableArray<NSString *> *lines, NSMutableArray *skips)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = role;
    const char *label = role == SC38_ROLE_FRONT ? "dang mo tren iPhone" : role == SC38_ROLE_OTHER ? "dang chay khac" : "CHUA chay (mau am)";
    @try
    {
        long long pidBefore = 0, pidAfter = 0;
        SC38PidState before = SC38PidOfApp(app, &pidBefore, skips);

        id identity = ((id (*)(id, SEL, id, BOOL, id))objc_msgSend)(manager, sel, app, NO, UIWindowSceneSessionRoleApplication);

        SC38PidState after = SC38PidOfApp(app, &pidAfter, skips);
        Class idCls = NSClassFromString(@"FBSSceneIdentity");
        s.identityPresent = identity != nil;
        s.identityTyped = identity && idCls && [identity isKindOfClass:idCls];

        id handle = nil, scene = nil, cp = nil;
        NSString *ident = nil, *hBid = nil, *sIdent = nil, *cpBid = nil;
        long long cpPid = 0;
        if (s.identityTyped)
        {
            ident = SC38Str(SCGetObj(identity, @"identifier", skips));
            handle = SCSigOK(manager, @"existingSceneHandleForSceneIdentity:", @"@@:@", skips)
                ? objcInvoke_1(manager, @"existingSceneHandleForSceneIdentity:", identity) : nil;
            hBid = SC38Str(SCGetObj(SCGetObj(handle, @"application", skips), @"bundleIdentifier", skips));
            scene = SCGetObj(handle, @"sceneIfExists", skips);
            sIdent = SC38Str(SCGetObj(scene, @"identifier", skips));
            cp = SCGetObj(scene, @"clientProcess", skips);
            cpBid = SC38Str(SCGetObj(cp, @"bundleIdentifier", skips));
            cpPid = SC38PidOfProcess(cp, skips);
        }

        if (role == SC38_ROLE_NEG)
        {
            s.pidStable = (before == SC38_PID_NONE && after == SC38_PID_NONE);
            s.liveScene = SC38PidValid(cpPid);
        }
        else
        {
            s.pidStable = (before == SC38_PID_OK && after == SC38_PID_OK && pidBefore == pidAfter);
            s.f[0] = SC38CmpStr(ident.UTF8String, sIdent.UTF8String);
            s.f[1] = SC38CmpStr(bid.UTF8String, hBid.UTF8String);
            s.f[2] = SC38CmpStr(bid.UTF8String, cpBid.UTF8String);
            s.f[3] = SC38CmpPid(pidAfter, cpPid);
            s.multi = SC38SceneCount(manager, bid, skips);
        }

        [lines addObject:[NSString stringWithFormat:@"  [%s] %@ tien trinh truoc=%s sau=%s",
                          label, SCStr(bid),
                          before == SC38_PID_OK ? "co" : before == SC38_PID_NONE ? "khong (processState nil)" : "KHONG RO",
                          after == SC38_PID_OK ? (role == SC38_ROLE_NEG ? "co -> BAT THUONG" : (pidBefore == pidAfter ? "co, on dinh" : "co, DOI")) :
                          after == SC38_PID_NONE ? "khong" : "KHONG RO"]];
        if (!identity) [lines addObject:@"    identity = nil"];
        else
        {
            [lines addObject:[NSString stringWithFormat:@"    identity lop=%s%s identifier=%@", object_getClassName(identity),
                              s.identityTyped ? "" : " (SAI KIEU)", SCStr(ident)]];
            [lines addObject:[NSString stringWithFormat:@"    handle lop=%s app=%@; scene lop=%s identifier=%@; client=%@ pid client=%s",
                              handle ? object_getClassName(handle) : "nil", SCStr(hBid), scene ? object_getClassName(scene) : "nil",
                              SCStr(sIdent), SCStr(cpBid), cpPid ? "hop le" : "KHONG RO"]];
        }
        if (role != SC38_ROLE_NEG)
            [lines addObject:[NSString stringWithFormat:@"    doi chieu: (1) identifier scene %s (2) bundle handle %s (3) bundle client %s (4) pid client %s; so scene cua app=%s",
                              SC38CmpName(s.f[0]), SC38CmpName(s.f[1]), SC38CmpName(s.f[2]), SC38CmpName(s.f[3]),
                              s.multi == SC38_MULTI_ONE ? "1" : s.multi == SC38_MULTI_MANY ? "NHIEU (khong phan biet duoc)" : s.multi == SC38_MULTI_ZERO ? "0" : "KHONG RO"]];
    }
    @catch (NSException *e)
    {
        s.threw = 1;
        [lines addObject:[NSString stringWithFormat:@"    LOI: %@", e.name]];
    }
    [lines addObject:[NSString stringWithFormat:@"    => %s", SC38OutcomeName(SC38Classify(&s))]];
    return s;
}

void SCSceneIdentityDryRun(void)
{
    static int sRunNo = 0; // lan do thu k trong phien SpringBoard (moi cua so do toi da 1 lan, SCSplitWindow)
    sRunNo++;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSMutableArray *skips = [NSMutableArray array];
    SC38Sample samples[SC38_MAX_SAMPLES];
    int nSamples = 0;
    SC38Plan plan;
    memset(&plan, 0, sizeof(plan));
    BOOL ran = NO;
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
            ran = YES;
            // App phia truoc: nguon rieng (getter cua SpringBoard), kiem bundle + PID; KHONG thay bang app dau tien co PID
            id front = SCGetObj([UIApplication sharedApplication], @"_accessibilityFrontMostApplication", skips);
            NSString *frontBid = SC38Str(SCGetObj(front, @"bundleIdentifier", skips));
            SC38PidState frontPid = SC38PidOfApp(front, NULL, skips);
            SC38PlanInit(&plan, frontBid.UTF8String, frontPid);
            if (!front) [lines addObject:@"  khong xac dinh duoc app phia truoc"];
            else if (!plan.haveFront) [lines addObject:[NSString stringWithFormat:@"  app phia truoc KHONG dung duoc (bundle %@, tien trinh %s)", frontBid ? @"hop le" : @"KHONG RO", frontPid == SC38_PID_OK ? "co" : "KHONG RO"]];

            NSSet<NSString *> *running = SC38RunningBundles(ctrl, skips);
            if (!running) [lines addObject:@"  nguon thu hai (runningApplications) KHONG RO -> khong chon mau am"];

            NSMutableArray *picked = [NSMutableArray array];
            NSMutableArray *roles = [NSMutableArray array];
            if (plan.haveFront) { [picked addObject:front]; [roles addObject:@(SC38_ROLE_FRONT)]; }
            for (id app in all)
            {
                if (SC38PlanShouldStop(&plan)) break;
                NSString *b = SC38Str(SCGetObj(app, @"bundleIdentifier", skips));
                SC38AppRec r;
                r.bundle = b.UTF8String;
                r.pid = SC38PidOfApp(app, NULL, skips);
                r.inRunningList = !running || !b ? SC38_TRI_UNKNOWN : ([running containsObject:b] ? SC38_TRI_YES : SC38_TRI_NO);
                r.isApple = [b hasPrefix:@"com.apple."] ? 1 : 0;
                SC38Pick pk = SC38PlanFeed(&plan, &r);
                if (pk == SC38_PICK_OTHER) { [picked addObject:app]; [roles addObject:@(SC38_ROLE_OTHER)]; }
                else if (pk == SC38_PICK_NEG) { [picked addObject:app]; [roles addObject:@(SC38_ROLE_NEG)]; }
            }
            if (!plan.truncated && !SC38PlanDone(&plan) && plan.scanned >= SC38_SCAN_MAX) plan.truncated = 1;
            [lines addObject:[NSString stringWithFormat:@"  chon mau: duyet %d app%s; phia truoc=%d, khac=%d/%d, am=%d; bo: khong bundle %d, trung %d, tien trinh KHONG RO %d, am thieu nguon doc lap %d",
                              plan.scanned, plan.truncated ? " (CAT vi gioi han, chua du mau)" : "", plan.haveFront, plan.nOther, SC38_MAX_OTHER, plan.haveNeg,
                              plan.rejNoBundle, plan.rejDup, plan.rejPidUnknown, plan.negNoEvidence]];

            for (NSUInteger i = 0; i < picked.count && nSamples < SC38_MAX_SAMPLES; i++)
            {
                id app = picked[i];
                NSString *b = SC38Str(SCGetObj(app, @"bundleIdentifier", skips));
                samples[nSamples++] = SC38MeasureOne(manager, sel, app, b, (SC38Role)[roles[i] intValue], lines, skips);
            }
        }
    }
    @catch (NSException *e) { [lines addObject:[NSString stringWithFormat:@"  LOI: %@", e.name]]; }

    unsigned flags = 0;
    SC38Verdict v = ran ? SC38BlockVerdict(samples, nSamples, plan.truncated, &flags) : SC38_V_MOHO;
    if (!ran) flags = SC38F_NO_FRONT | SC38F_NO_NEG;
    [lines addObject:[NSString stringWithFormat:@"  KET LUAN KHOI: %s [%s%s%s%s%s%s]", SC38VerdictName(v),
                      (flags & SC38F_NO_FRONT) ? "thieu app phia truoc; " : "", (flags & SC38F_NO_NEG) ? "thieu mau am; " : "",
                      (flags & SC38F_UNCLEAR) ? "co mau KHONG RO; " : "", (flags & SC38F_LECH) ? "co LECH; " : "",
                      (flags & SC38F_ANOMALY) ? "BAT THUONG; " : "", (flags & SC38F_TRUNC) ? "cat vi gioi han; " : ""]];
    [lines addObject:@"  Ghi chu: ket luan A can 2 khoi DU voi 2 app phia truoc KHAC nhau tren 2 cua so KHAC nhau. Khong suy ra goi YES / duong host an toan."];

    if (skips.count)
    {
        // gop trung lap; toi da 8 muc de han che kich thuoc khoi
        NSOrderedSet *uniq = [NSOrderedSet orderedSetWithArray:skips];
        NSArray *u = uniq.array;
        NSArray *shown = u.count > 8 ? [u subarrayWithRange:NSMakeRange(0, 8)] : u;
        [lines addObject:[NSString stringWithFormat:@"  KHONG RO, khong goi: %@%@", [shown componentsJoinedByString:@"; "],
                          u.count > 8 ? [NSString stringWithFormat:@" (+%lu muc khac)", (unsigned long)(u.count - 8)] : @""]];
    }

    NSString *block = [NSString stringWithFormat:@"[SplitCar] SC-038 DO KHO lan %d (chi doc, createPrimaryIfRequired:NO, khong mo khoa, khong yeu cau tao scene (y dinh, chua do); ket qua chi de tham khao):\n%@",
                       sRunNo, [lines componentsJoinedByString:@"\n"]];
    block = SCRedactString(block); // SC-038.3: loc TRUOC ca hai kenh
    NSLog(@"%@", block);
    SCFileLogWrite(block);
}

#endif // SC_SC038_CORE_ONLY
