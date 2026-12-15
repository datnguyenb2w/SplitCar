#ifndef SC_SC038_CORE_ONLY
#import "common.h"
#import "SCRedact.h"
#endif

// ===== SC-038 NV-03A: loi C thuan (kiem thu: tests/sc038_core_test.c)

// Phan nay la C thuan (hop le ca C va C++), khong dung Foundation/UIKit, de test chay doc lap tren Linux/macOS:
//   cc  -std=c11   -Wall -Wextra -Werror -o /tmp/sc038 tests/sc038_core_test.c && /tmp/sc038
//   c++ -std=c++17 -Wall -Wextra -Werror -x c++ -o /tmp/sc038pp tests/sc038_core_test.c && /tmp/sc038pp
// Test include file nay voi SC_SC038_CORE_ONLY: moi phan Objective-C ben duoi bi loai.
// Quy tac (phan bien Codex Issue #7, issuecomment-7736485180; vong 1 PR #8, review 6355265866):
//  - PID chi hop le khi la so nguyen DUONG (<= INT_MAX); 0, am, thieu getter/sai ABI -> KHONG RO.
//    PID khong bao gio la bang chung duy nhat.
//  - Ba trang thai tach biet: doc duoc ra nil / KHONG doc duoc / co bang chung song. Mat kha nang quan sat -> KHONG RO.
//  - Chuoi chi dem khi khac rong, khong chua NUL nhung, ngan hon SC38_BID_MAX; nguoc lai KHONG RO.
//  - Loai trung bang bundle hop le (khong theo con tro). Toi da 2 app khac co tien trinh.
//  - Mau am chi khi: khong phai com.apple.*, processState doc duoc ra nil VA danh sach runningApplications
//    (nguon thu hai) xac nhan khong co. Danh sach rong, hoac mau thuan voi app co PID da duyet -> khong dung.
//  - Truoc moi lan goi ung vien: kiem lai mau (lop, bundle, trang thai theo vai tro); mat dieu kien -> khong goi.
//    Thay BAT THUONG -> dung moi lan goi tiep theo.
//  - Ket luan khoi: SAI > BAT THUONG > MO HO > DU. DU chi trong pham vi khoi nay. Khoi dang do / het ngan sach -> khong DU.

#include <limits.h>
#include <string.h>

#define SC38_MAX_OTHER   2
#define SC38_SCAN_MAX    400   // so app duyet toi da moi lan do
#define SC38_BID_MAX     256   // do dai chuoi toi da (gom ky tu ket thuc)
#define SC38_MAX_SAMPLES 4     // 1 phia truoc + 2 khac + 1 am

typedef enum { SC38_PID_UNKNOWN = 0, SC38_PID_NONE = 1, SC38_PID_OK = 2 } SC38PidState;
typedef enum { SC38_TRI_UNKNOWN = 0, SC38_TRI_NO = 1, SC38_TRI_YES = 2 } SC38Tri;
typedef enum { SC38_CMP_UNKNOWN = 0, SC38_CMP_MATCH = 1, SC38_CMP_MISMATCH = 2 } SC38Cmp;
typedef enum { SC38_ROLE_FRONT = 0, SC38_ROLE_OTHER = 1, SC38_ROLE_NEG = 2 } SC38Role;
typedef enum { SC38_MULTI_UNKNOWN = 0, SC38_MULTI_ONE = 1, SC38_MULTI_MANY = 2, SC38_MULTI_ZERO = 3 } SC38Multi;
typedef enum { SC38_CLIENT_UNKNOWN = 0, SC38_CLIENT_NONE = 1, SC38_CLIENT_LIVE = 2 } SC38Client;
typedef enum { SC38_PICK_NONE = 0, SC38_PICK_OTHER = 1, SC38_PICK_NEG = 2 } SC38Pick;
typedef enum
{
    SC38_S_OK = 0,       // mau duong: du 4 truong KHOP, on dinh, dung 1 scene va ghep duoc
    SC38_S_LECH = 1,     // mau duong on dinh, co truong LECH xac thuc
    SC38_S_UNCLEAR = 2,  // mau duong thieu bang chung / khong goi
    SC38_S_ANOMALY = 3,  // quan sat thay thay doi ngoai du kien (khong suy ra do phep do gay ra)
    SC38_N_NIL = 4,      // mau am: identity nil
    SC38_N_OLD = 5,      // mau am: co danh tinh dung kieu, khong co client (tuoi danh tinh chua xac dinh)
    SC38_N_UNCLEAR = 6   // mau am: thieu bang chung / khong goi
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

// Nhu tren, nhung con doi chieu voi so byte thuc cua chuoi nguon: lech (co NUL nhung) -> 0
static inline size_t SC38StrLenOKN(const char *s, size_t declaredBytes)
{
    size_t n = SC38StrLenOK(s);
    return (n && n == declaredBytes) ? n : 0;
}

static inline SC38Cmp SC38CmpStr(const char *a, const char *b)
{
    if (!SC38StrLenOK(a) || !SC38StrLenOK(b)) return SC38_CMP_UNKNOWN;
    return strcmp(a, b) == 0 ? SC38_CMP_MATCH : SC38_CMP_MISMATCH;
}

typedef struct
{
    const char *bundle;     // UTF-8 da kiem (khong NUL nhung), co the NULL
    SC38PidState pid;
    SC38Tri inRunningList;  // nguon doc lap thu hai
    int isApple;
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
    int listContradict, negDropped;
    int rejNoBundle, rejDup, rejPidUnknown, negNoEvidence;
} SC38Plan;

static inline void SC38CopyBid(char *dst, const char *src)
{
    size_t n = SC38StrLenOK(src);
    memcpy(dst, src, n);
    dst[n] = 0;
}

// App phia truoc chi duoc nhan khi bundle hop le VA co PID hop le (nguon: getter app phia truoc)
static inline void SC38PlanInit(SC38Plan *p, const char *frontBundle, SC38PidState frontPid)
{
    memset(p, 0, sizeof(*p));
    if (SC38StrLenOK(frontBundle) && frontPid == SC38_PID_OK)
    {
        p->haveFront = 1;
        SC38CopyBid(p->frontBid, frontBundle);
    }
}

// App phia truoc co PID ma danh sach noi "khong chay" -> danh sach mau thuan, khong dung lam xac nhan am
static inline void SC38PlanNoteFront(SC38Plan *p, SC38Tri frontInList)
{
    if (p->haveFront && frontInList == SC38_TRI_NO) p->listContradict = 1;
}

static inline int SC38PlanDone(const SC38Plan *p) { return p->nOther >= SC38_MAX_OTHER && p->haveNeg; }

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
    if (r->pid == SC38_PID_OK && r->inRunningList == SC38_TRI_NO) p->listContradict = 1;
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
        if (r->inRunningList != SC38_TRI_NO || p->listContradict) { p->negNoEvidence++; return SC38_PICK_NONE; }
        p->haveNeg = 1;
        SC38CopyBid(p->negBid, r->bundle);
        return SC38_PICK_NEG;
    }
    p->rejPidUnknown++;
    return SC38_PICK_NONE;
}

// Goi sau vong duyet: neu danh sach mau thuan (phat hien sau khi da chon am) thi bo mau am
static inline void SC38PlanFinish(SC38Plan *p)
{
    if (p->listContradict && p->haveNeg) { p->haveNeg = 0; p->negBid[0] = 0; p->negDropped = 1; }
}

typedef struct
{
    SC38Role role;
    int called;             // ung vien da duoc goi cho mau nay
    int precheckFail;       // khong goi: mau mat dieu kien ngay truoc khi goi
    int notRun;             // khong goi: da dung vi BAT THUONG o mau truoc
    int threw;              // ngoai le trong luc do mau
    int identityPresent;    // ung vien tra ve khac nil
    int identityTyped;      // dung lop FBSSceneIdentity
    SC38Cmp f[4];           // duong: (1) identifier scene (2) bundle handle (3) bundle client (4) pid client
    int pidStable;          // duong: PID truoc == sau goi == cuoi quan sat, deu hop le
    SC38Multi multi;        // duong: so scene cua app trong allScenes
    SC38Cmp uniqueScene;    // duong: identifier cua scene duy nhat trong allScenes vs scene cua handle
    SC38PidState negBefore; // am: trang thai tien trinh o lan doc cuoi truoc goi (chinh lan doc lam dieu kien goi)
    SC38PidState negAfter;  // am: trang thai tien trinh sau goi (luu ngay khi doc duoc, R2.2)
    SC38Client negClient;   // am: client cua scene theo identity
    int stoppedHere;        // mau nay lam bo chay dung (R2.3)
} SC38Sample;

static inline SC38Outcome SC38Classify(const SC38Sample *s)
{
    if (s->role == SC38_ROLE_NEG)
    {
        if (s->notRun || s->precheckFail || !s->called) return SC38_N_UNCLEAR;
        // R2.2: bang chung song da doc duoc thi giu, ke ca khi getter sau do nem ngoai le
        if (s->negAfter == SC38_PID_OK || s->negClient == SC38_CLIENT_LIVE) return SC38_S_ANOMALY;
        if (s->threw) return SC38_N_UNCLEAR;
        if (s->negBefore != SC38_PID_NONE) return SC38_N_UNCLEAR;
        if (s->negAfter != SC38_PID_NONE || s->negClient != SC38_CLIENT_NONE) return SC38_N_UNCLEAR;
        if (!s->identityPresent) return SC38_N_NIL;
        if (!s->identityTyped) return SC38_N_UNCLEAR;
        return SC38_N_OLD;
    }
    if (s->notRun || s->precheckFail || !s->called) return SC38_S_UNCLEAR;
    if (!s->pidStable || !s->identityPresent || !s->identityTyped) return SC38_S_UNCLEAR;
    // R2.2: LECH xac thuc tren mau on dinh khong bi ngoai le sau do (vd. luc ghi log) che mat
    for (int i = 0; i < 4; i++) if (s->f[i] == SC38_CMP_MISMATCH) return SC38_S_LECH;
    if (s->threw) return SC38_S_UNCLEAR;
    for (int i = 0; i < 4; i++) if (s->f[i] != SC38_CMP_MATCH) return SC38_S_UNCLEAR;
    if (s->multi != SC38_MULTI_ONE) return SC38_S_UNCLEAR;
    if (s->uniqueScene != SC38_CMP_MATCH) return SC38_S_UNCLEAR;
    return SC38_S_OK;
}

// Bo chay ke hoach: moi mau toi da MOT lan goi ung vien; kiem lai truoc khi goi; dung khi BAT THUONG.
// R2.1: pre thuc hien LAN DOC TRANG THAI CUOI truoc goi; chinh ket qua do vua la dieu kien goi (quyet dinh o
// day, theo vai tro) vua la du lieu "truoc" truyen cho meas. meas KHONG duoc doc lai truoc khi goi ung vien,
// va dat out->called = 1 dung luc cham ung vien.
typedef int (*SC38PreFn)(void *ctx, int i, SC38PidState *state, long long *pid); // 1 = lop/bundle con dung
typedef void (*SC38MeasureFn)(void *ctx, int i, SC38PidState before, long long pidBefore, SC38Sample *out);
typedef struct { int calls, stopped, stoppedAfter, notRun, precheckFail; } SC38RunInfo;

// Trang thai o lan doc cuoi co cho phep goi ung vien voi vai tro nay khong
static inline int SC38PreAllows(SC38Role role, SC38PidState st, long long pid)
{
    if (role == SC38_ROLE_NEG) return st == SC38_PID_NONE;
    return st == SC38_PID_OK && SC38PidValid(pid);
}

static inline void SC38RunPlan(const SC38Role *roles, int n, SC38PreFn pre, SC38MeasureFn meas, void *ctx, SC38Sample *out, SC38RunInfo *info)
{
    memset(info, 0, sizeof(*info));
    info->stoppedAfter = -1;
    for (int i = 0; i < n; i++) { memset(&out[i], 0, sizeof(out[i])); out[i].role = roles[i]; }
    for (int i = 0; i < n; i++)
    {
        if (info->stopped) { out[i].notRun = 1; info->notRun++; continue; }
        SC38PidState st = SC38_PID_UNKNOWN;
        long long pid = 0;
        if (!pre(ctx, i, &st, &pid) || !SC38PreAllows(roles[i], st, pid)) { out[i].precheckFail = 1; info->precheckFail++; continue; }
        meas(ctx, i, st, pid, &out[i]);
        out[i].role = roles[i];
        if (out[i].called) info->calls++; // chi dem lan thuc su cham ung vien
        if (SC38Classify(&out[i]) == SC38_S_ANOMALY) { info->stopped = 1; info->stoppedAfter = i; out[i].stoppedHere = 1; }
    }
}

// Co dau hieu cua khoi
enum
{
    SC38F_NO_FRONT = 1, SC38F_NO_NEG = 2, SC38F_UNCLEAR = 4, SC38F_LECH = 8, SC38F_ANOMALY = 16,
    SC38F_TRUNC = 32, SC38F_INCOMPLETE = 64, SC38F_STOPPED = 128
};

// incomplete: khoi dang do (ngoai le ngoai phep do tung mau, het ngan sach thao tac...)
static inline SC38Verdict SC38BlockVerdict(const SC38Sample *s, int n, int truncated, int incomplete, unsigned *flagsOut)
{
    unsigned fl = 0;
    int frontOK = 0, negOK = 0, haveFront = 0, haveNeg = 0;
    for (int i = 0; i < n; i++)
    {
        SC38Outcome o = SC38Classify(&s[i]);
        if (o == SC38_S_LECH) fl |= SC38F_LECH;
        else if (o == SC38_S_ANOMALY) fl |= SC38F_ANOMALY;
        else if (o == SC38_S_UNCLEAR || o == SC38_N_UNCLEAR) fl |= SC38F_UNCLEAR;
        if (s[i].notRun || s[i].stoppedHere) fl |= SC38F_STOPPED; // R2.3: ca khi mau dung la mau cuoi
        if (s[i].role == SC38_ROLE_FRONT) { haveFront++; if (o == SC38_S_OK) frontOK++; }
        if (s[i].role == SC38_ROLE_NEG) { haveNeg++; if (o == SC38_N_NIL || o == SC38_N_OLD) negOK++; }
    }
    if (haveFront != 1) fl |= SC38F_NO_FRONT;
    if (haveNeg != 1) fl |= SC38F_NO_NEG;
    if (truncated) fl |= SC38F_TRUNC;
    if (incomplete) fl |= SC38F_INCOMPLETE;
    if (flagsOut) *flagsOut = fl;
    if (fl & SC38F_LECH) return SC38_V_SAI;
    if (fl & SC38F_ANOMALY) return SC38_V_BATTHUONG;
    if ((fl & (SC38F_NO_FRONT | SC38F_NO_NEG | SC38F_UNCLEAR | SC38F_INCOMPLETE | SC38F_STOPPED)) || frontOK != 1 || negOK != 1)
        return SC38_V_MOHO;
    return SC38_V_DU;
}

static inline const char *SC38VerdictName(SC38Verdict v)
{
    switch (v)
    {
        case SC38_V_DU: return "DU (chi trong khoi nay, scene hien huu, tham so NO)";
        case SC38_V_SAI: return "SAI";
        case SC38_V_BATTHUONG: return "BAT THUONG (da dung cac lan goi tiep, bao lai)";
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
        case SC38_S_ANOMALY: return "BAT THUONG (quan sat thay doi)";
        case SC38_N_NIL: return "am: identity nil";
        case SC38_N_OLD: return "am: co danh tinh, khong co client (tuoi chua xac dinh)";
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
// luon co mat (toi da 5), (2) danh toi da 15 dong cho method chua "running"/"process" cua SBApplication va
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

        static const int kMaxCandLines = 5;
        int candShown = (int)MIN((NSUInteger)kMaxCandLines, cand.count);
        NSMutableArray<NSString *> *lines = [NSMutableArray arrayWithArray:[cand subarrayWithRange:NSMakeRange(0, candShown)]];
        int procShown = (int)MIN((NSUInteger)kMaxProcLines, proc.count);
        if (procShown) [lines addObject:@"  -- running/process (SBApplication, SBApplicationController):"];
        [lines addObjectsFromArray:[proc subarrayWithRange:NSMakeRange(0, procShown)]];
        if (rest.count) [lines addObject:@"  -- scene/identity:"];
        int room = kMaxLines - (int)lines.count;
        int restShown = room > 0 ? (int)MIN((NSUInteger)room, rest.count) : 0;
        [lines addObjectsFromArray:[rest subarrayWithRange:NSMakeRange(0, restShown)]];
        int skipProc = (int)proc.count - procShown, skipRest = (int)rest.count - restShown, skipCand = (int)cand.count - candShown;

        NSString *block = [NSString stringWithFormat:@"[SplitCar] CHAN DOAN SC-038: method co 'scene'/'identity' (+ 'running'/'process' cua SBApplication*) (%lu dong, tran %d; ung vien giu toi da %d; bo %d dong ung vien, %d dong scene/identity, %d dong running/process; chi doc metadata, khong goi):\n%@",
                           (unsigned long)lines.count, kMaxLines, kMaxCandLines, skipCand, skipRest, skipProc,
                           [lines componentsJoinedByString:@"\n"]];
        block = SCRedactString(block); // NV-03A R6: loc ca khoi metadata truoc hai kenh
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
// NV-03A: chon mau va ket luan theo loi C thuan o tren. Gioi han chi phi: toi da kSC38OpsMax lan doc
// getter cho ca lan do (vuot -> dung, khoi dang do -> khong DU); danh sach "KHONG RO" toi da 8 muc (gop ngay khi thu).
// Gioi han: tham so NO khong tu chung minh ham khong co tac dung phu; ket qua chi de tham khao,
// KHONG dung de mo khoa chia doi, KHONG suy ra goi YES an toan.

static const NSInteger kSC38OpsMax = 3000;
static const NSUInteger kSC38SkipsMax = 8;

@interface SC38Ctx : NSObject
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *skips;
@property (nonatomic) NSUInteger skipExtra;
@property (nonatomic) NSInteger ops;
@property (nonatomic) BOOL exhausted;
@property (nonatomic, strong) id manager;
@property (nonatomic) SEL candSel;
@property (nonatomic, strong) NSMutableArray *apps;              // doi tuong app theo thu tu ke hoach
@property (nonatomic, strong) NSMutableArray<NSString *> *bids;  // bundle da chon tuong ung
@property (nonatomic, strong) NSMutableArray<NSString *> *lines;
@property (nonatomic) const SC38Role *roles;                       // vai tro theo thu tu ke hoach (mang tren stack)
@end
@implementation SC38Ctx
@end

static void SC38Skip(SC38Ctx *c, NSString *s)
{
    if (!s || [c.skips containsObject:s]) return;
    if (c.skips.count < kSC38SkipsMax) [c.skips addObject:s]; else c.skipExtra++;
}

// YES neu method `sel` cua `o` co encoding chuan hoa = expect. Moi lan kiem tinh vao ngan sach thao tac.
static BOOL SCSigOK(id o, NSString *sel, NSString *expect, SC38Ctx *c)
{
    if (!o) return NO;
    if (++c.ops > kSC38OpsMax) { c.exhausted = YES; return NO; }
    Method m = class_getInstanceMethod(object_getClass(o), NSSelectorFromString(sel));
    if (!m) { SC38Skip(c, [NSString stringWithFormat:@"%@ (khong co)", sel]); return NO; }
    NSString *norm = SCNormalizeEncoding(method_getTypeEncoding(m));
    if ([norm isEqualToString:expect]) return YES;
    SC38Skip(c, [NSString stringWithFormat:@"%@ (chu ky %s, can %@)", sel, method_getTypeEncoding(m) ?: "?", expect]);
    return NO;
}

// Doc getter tra ve object. *st = 1: doc duoc (gia tri co the nil); 0: KHONG doc duoc (khong co doi tuong,
// thieu method, sai chu ky, het ngan sach).
static id SC38Get(id o, NSString *sel, SC38Ctx *c, int *st)
{
    if (st) *st = 0;
    if (!o || !SCSigOK(o, sel, @"@@:", c)) return nil;
    if (st) *st = 1;
    return objcInvoke(o, sel);
}

static id SCGetObj(id o, NSString *sel, SC38Ctx *c) { return SC38Get(o, sel, c, NULL); }

// Chuoi hop le = NSString, khac rong, KHONG chua NUL nhung, ngan hon SC38_BID_MAX byte UTF-8; nguoc lai nil
static NSString *SC38Str(id o)
{
    if (![o isKindOfClass:[NSString class]]) return nil;
    NSString *s = o;
    const char *u = s.UTF8String;
    return SC38StrLenOKN(u, [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding]) ? s : nil;
}

static NSString *SCStr(id o)
{
    if (!o) return @"nil";
    NSString *s = SC38Str(o);
    return s ?: @"<khong hop le>";
}

// PID qua getter `pid` (i@:). 0 = khong doc duoc hoac khong hop le.
static long long SC38PidOfProcess(id proc, SC38Ctx *c)
{
    if (!proc || !SCSigOK(proc, @"pid", @"i@:", c)) return 0;
    int pid = objcInvokeT(proc, @"pid", int);
    return SC38PidValid(pid) ? pid : 0;
}

// processState -> pid (thay isRunning, khong co tren iOS 16.7.10).
// NONE chi khi processState DOC DUOC va bang nil; khong doc duoc / pid khong hop le -> UNKNOWN.
static SC38PidState SC38PidOfApp(id app, long long *pidOut, SC38Ctx *c)
{
    if (pidOut) *pidOut = 0;
    int st = 0;
    id ps = SC38Get(app, @"processState", c, &st);
    if (!st) return SC38_PID_UNKNOWN;
    if (!ps) return SC38_PID_NONE;
    long long pid = SC38PidOfProcess(ps, c);
    if (!pid) return SC38_PID_UNKNOWN;
    if (pidOut) *pidOut = pid;
    return SC38_PID_OK;
}

// Nguon thu hai cho mau am. Rong, khong dung kieu, qua dai, hoac co phan tu khong doc duoc bundle -> nil (KHONG RO).
static NSSet<NSString *> *SC38RunningBundles(id ctrl, SC38Ctx *c)
{
    id list = SCGetObj(ctrl, @"runningApplications", c);
    if (![list isKindOfClass:[NSArray class]] && ![list isKindOfClass:[NSSet class]]) return nil;
    if ([(NSArray *)list count] == 0 || [(NSArray *)list count] > SC38_SCAN_MAX) return nil;
    NSMutableSet *out = [NSMutableSet set];
    for (id a in (id<NSFastEnumeration>)list)
    {
        NSString *b = SC38Str(SCGetObj(a, @"bundleIdentifier", c));
        if (!b) return nil;
        [out addObject:b];
    }
    return out;
}

// So scene trong allScenes cua manager co client mang bundle `bid`; neu dung 1, tra identifier cua scene do.
static SC38Multi SC38SceneCount(id manager, NSString *bid, NSString **uniqueIdOut, SC38Ctx *c)
{
    if (uniqueIdOut) *uniqueIdOut = nil;
    id all = SCGetObj(manager, @"allScenes", c);
    if (![all isKindOfClass:[NSArray class]] && ![all isKindOfClass:[NSSet class]]) return SC38_MULTI_UNKNOWN;
    int n = 0, seen = 0;
    NSString *lastId = nil;
    for (id sc in (id<NSFastEnumeration>)all)
    {
        if (++seen > 200) return SC38_MULTI_UNKNOWN;
        NSString *cb = SC38Str(SCGetObj(SCGetObj(sc, @"clientProcess", c), @"bundleIdentifier", c));
        if (!cb) return SC38_MULTI_UNKNOWN;
        if ([cb isEqualToString:bid]) { n++; lastId = SC38Str(SCGetObj(sc, @"identifier", c)); }
    }
    if (n == 1 && uniqueIdOut) *uniqueIdOut = lastId;
    return n == 0 ? SC38_MULTI_ZERO : n == 1 ? SC38_MULTI_ONE : SC38_MULTI_MANY;
}

// Kiem lai mau ngay truoc khi goi (R2): dung lop SBApplication, dung bundle da chon, trang thai hop vai tro.

static int SC38Pre(void *ctxp, int i, SC38PidState *stOut, long long *pidOut)
{
    SC38Ctx *c = (__bridge SC38Ctx *)ctxp;
    *stOut = SC38_PID_UNKNOWN;
    *pidOut = 0;
    @try
    {
        id app = c.apps[i];
        NSString *bid = c.bids[i];
        Class cls = NSClassFromString(@"SBApplication");
        if (!cls || ![app isKindOfClass:cls])
        {
            [c.lines addObject:[NSString stringWithFormat:@"  [mau %d] KHONG goi: doi tuong khong dung lop SBApplication", i + 1]];
            return 0;
        }
        NSString *b = SC38Str(SCGetObj(app, @"bundleIdentifier", c));
        if (![b isEqualToString:bid])
        {
            [c.lines addObject:[NSString stringWithFormat:@"  [mau %d] KHONG goi: bundle doi hoac khong doc duoc", i + 1]];
            return 0;
        }
        // R2.1: LAN DOC CUOI truoc goi; bo chay dung chinh ket qua nay lam dieu kien goi va du lieu "truoc".
        // Het ngan sach -> SC38PidOfApp tra UNKNOWN -> khong goi.
        *stOut = SC38PidOfApp(app, pidOut, c);
        if (!SC38PreAllows(c.roles[i], *stOut, *pidOut))
            [c.lines addObject:[NSString stringWithFormat:@"  [mau %d] %@ KHONG goi: trang thai tien trinh o lan doc cuoi %s (thieu bang chung)", i + 1, SCStr(bid),
                                *stOut == SC38_PID_OK ? "co tien trinh" : *stOut == SC38_PID_NONE ? "khong co tien trinh" : "KHONG RO"]];
        return 1;
    }
    @catch (NSException *e)
    {
        *stOut = SC38_PID_UNKNOWN;
        [c.lines addObject:[NSString stringWithFormat:@"  [mau %d] KHONG goi: LOI %@", i + 1, e.name]];
        return 0;
    }
}

static void SC38Measure(void *ctxp, int i, SC38PidState before, long long pidBefore, SC38Sample *s)
{
    SC38Ctx *c = (__bridge SC38Ctx *)ctxp;
    SC38Role role = c.roles[i];
    const char *label = role == SC38_ROLE_FRONT ? "dang mo tren iPhone" : role == SC38_ROLE_OTHER ? "dang chay khac" : "CHUA chay (mau am)";
    NSString *bid = c.bids[i];
    @try
    {
        id app = c.apps[i];
        long long pidAfter = 0, pidEnd = 0;
        if (role == SC38_ROLE_NEG) s->negBefore = before;

        // R2.1: goi NGAY, khong doc lai trang thai giua lan doc cuoi (SC38Pre) va loi goi
        s->called = 1;
        id identity = ((id (*)(id, SEL, id, BOOL, id))objc_msgSend)(c.manager, c.candSel, app, NO, UIWindowSceneSessionRoleApplication);

        SC38PidState after = SC38PidOfApp(app, &pidAfter, c);
        if (role == SC38_ROLE_NEG) s->negAfter = after; // R2.2: luu bang chung ngay khi doc duoc
        Class idCls = NSClassFromString(@"FBSSceneIdentity");
        s->identityPresent = identity != nil;
        s->identityTyped = identity && idCls && [identity isKindOfClass:idCls];

        // Doc handle -> scene -> client voi trang thai tach biet (doc duoc ra nil / khong doc duoc / co gia tri)
        SC38Client client = SC38_CLIENT_UNKNOWN;
        id handle = nil, scene = nil, cp = nil;
        NSString *ident = nil, *hBid = nil, *sIdent = nil, *cpBid = nil;
        long long cpPid = 0;
        if (!identity) client = SC38_CLIENT_NONE;
        else if (s->identityTyped)
        {
            ident = SC38Str(SCGetObj(identity, @"identifier", c));
            int st = 0;
            if (SCSigOK(c.manager, @"existingSceneHandleForSceneIdentity:", @"@@:@", c))
            {
                st = 1;
                handle = objcInvoke_1(c.manager, @"existingSceneHandleForSceneIdentity:", identity);
            }
            if (!st) client = SC38_CLIENT_UNKNOWN;
            else if (!handle) client = SC38_CLIENT_NONE;
            else
            {
                hBid = SC38Str(SCGetObj(SCGetObj(handle, @"application", c), @"bundleIdentifier", c));
                scene = SC38Get(handle, @"sceneIfExists", c, &st);
                if (!st) client = SC38_CLIENT_UNKNOWN;
                else if (!scene) client = SC38_CLIENT_NONE;
                else
                {
                    sIdent = SC38Str(SCGetObj(scene, @"identifier", c));
                    cp = SC38Get(scene, @"clientProcess", c, &st);
                    if (!st) client = SC38_CLIENT_UNKNOWN;
                    else if (!cp) client = SC38_CLIENT_NONE;
                    else
                    {
                        cpBid = SC38Str(SCGetObj(cp, @"bundleIdentifier", c));
                        cpPid = SC38PidOfProcess(cp, c);
                        client = cpPid ? SC38_CLIENT_LIVE : SC38_CLIENT_UNKNOWN;
                        if (role == SC38_ROLE_NEG) s->negClient = client; // R2.2: luu ngay
                    }
                }
            }
        }

        NSString *uniqueId = nil;
        if (role == SC38_ROLE_NEG)
            s->negClient = client;
        else
        {
            s->multi = SC38SceneCount(c.manager, bid, &uniqueId, c);
            SC38PidState end = SC38PidOfApp(app, &pidEnd, c); // cuoi khoang quan sat
            s->pidStable = (before == SC38_PID_OK && after == SC38_PID_OK && end == SC38_PID_OK &&
                            pidBefore == pidAfter && pidAfter == pidEnd);
            s->f[0] = SC38CmpStr(ident.UTF8String, sIdent.UTF8String);
            s->f[1] = SC38CmpStr(bid.UTF8String, hBid.UTF8String);
            s->f[2] = SC38CmpStr(bid.UTF8String, cpBid.UTF8String);
            s->f[3] = SC38CmpPid(pidAfter, cpPid);
            s->uniqueScene = s->multi == SC38_MULTI_ONE ? SC38CmpStr(uniqueId.UTF8String, sIdent.UTF8String) : SC38_CMP_UNKNOWN;
        }

        const char *afterTxt = after == SC38_PID_OK ? (role == SC38_ROLE_NEG ? "co (thay doi)" : (pidBefore == pidAfter ? "co, on dinh" : "co, DOI")) :
                               after == SC38_PID_NONE ? "khong" : "KHONG RO";
        [c.lines addObject:[NSString stringWithFormat:@"  [%s] %@ tien trinh truoc=%s sau=%s",
                            label, SCStr(bid),
                            before == SC38_PID_OK ? "co" : before == SC38_PID_NONE ? "khong (processState nil)" : "KHONG RO", afterTxt]];
        if (!identity) [c.lines addObject:@"    identity = nil"];
        else
        {
            [c.lines addObject:[NSString stringWithFormat:@"    identity lop=%s%s identifier=%@", object_getClassName(identity),
                                s->identityTyped ? "" : " (SAI KIEU)", SCStr(ident)]];
            [c.lines addObject:[NSString stringWithFormat:@"    handle lop=%s app=%@; scene lop=%s identifier=%@; client=%@ (%s)",
                                handle ? object_getClassName(handle) : "nil", SCStr(hBid), scene ? object_getClassName(scene) : "nil",
                                SCStr(sIdent), SCStr(cpBid),
                                client == SC38_CLIENT_LIVE ? "co tien trinh" : client == SC38_CLIENT_NONE ? "khong co" : "KHONG RO"]];
        }
        if (role != SC38_ROLE_NEG)
            [c.lines addObject:[NSString stringWithFormat:@"    doi chieu: (1) identifier scene %s (2) bundle handle %s (3) bundle client %s (4) pid client %s; so scene cua app=%s, ghep scene duy nhat %s; PID on dinh den cuoi=%s",
                                SC38CmpName(s->f[0]), SC38CmpName(s->f[1]), SC38CmpName(s->f[2]), SC38CmpName(s->f[3]),
                                s->multi == SC38_MULTI_ONE ? "1" : s->multi == SC38_MULTI_MANY ? "NHIEU" : s->multi == SC38_MULTI_ZERO ? "0" : "KHONG RO",
                                SC38CmpName(s->uniqueScene), s->pidStable ? "CO" : "KHONG"]];
    }
    @catch (NSException *e)
    {
        s->threw = 1;
        [c.lines addObject:[NSString stringWithFormat:@"  [%s] %@ LOI: %@", label, SCStr(bid), e.name]];
    }
    s->role = role;
    [c.lines addObject:[NSString stringWithFormat:@"    => %s", SC38OutcomeName(SC38Classify(s))]];
}

void SCSceneIdentityDryRun(void)
{
    static int sRunNo = 0; // lan do thu k trong phien SpringBoard (moi cua so do toi da 1 lan, SCSplitWindow)
    sRunNo++;
    SC38Ctx *c = [SC38Ctx new];
    c.skips = [NSMutableOrderedSet orderedSet];
    c.lines = [NSMutableArray array];
    c.apps = [NSMutableArray array];
    c.bids = [NSMutableArray array];
    SC38Sample samples[SC38_MAX_SAMPLES];
    SC38Role roles[SC38_MAX_SAMPLES];
    int nSamples = 0;
    SC38Plan plan;
    memset(&plan, 0, sizeof(plan));
    SC38RunInfo info;
    memset(&info, 0, sizeof(info));
    BOOL ran = NO, incomplete = NO;
    @try
    {
        id manager = SCGetObj(objc_getClass("SBSceneManagerCoordinator"), @"mainDisplaySceneManager", c);
        id ctrl = SCGetObj(objc_getClass("SBApplicationController"), @"sharedInstance", c);
        NSArray *all = SCGetObj(ctrl, @"allApplications", c);
        SEL sel = NSSelectorFromString(@"sceneIdentityForApplication:createPrimaryIfRequired:sceneSessionRole:");
        BOOL candOK = manager && SCSigOK(manager, NSStringFromSelector(sel), @"@@:@B@", c);
        [c.lines addObject:[NSString stringWithFormat:@"  manager lop=%s; ung vien %@", manager ? object_getClassName(manager) : "nil", candOK ? @"khop @@:@B@" : @"KHONG khop / khong co"]];

        if (!manager || !ctrl || ![all isKindOfClass:[NSArray class]] || !candOK)
            [c.lines addObject:@"  KHONG chay do kho: phu thuoc thieu hoac chu ky khong khop"];
        else
        {
            ran = YES;
            c.manager = manager;
            c.candSel = sel;
            // App phia truoc: nguon rieng, kiem bundle + PID; KHONG thay bang app dau tien co PID
            id front = SCGetObj([UIApplication sharedApplication], @"_accessibilityFrontMostApplication", c);
            NSString *frontBid = SC38Str(SCGetObj(front, @"bundleIdentifier", c));
            SC38PidState frontPid = SC38PidOfApp(front, NULL, c);
            SC38PlanInit(&plan, frontBid.UTF8String, frontPid);
            if (!front) [c.lines addObject:@"  khong xac dinh duoc app phia truoc"];
            else if (!plan.haveFront)
                [c.lines addObject:[NSString stringWithFormat:@"  app phia truoc KHONG dung duoc (bundle %@, tien trinh %s)", frontBid ? @"hop le" : @"KHONG RO", frontPid == SC38_PID_OK ? "co" : "KHONG RO"]];

            NSSet<NSString *> *running = SC38RunningBundles(ctrl, c);
            if (!running) [c.lines addObject:@"  nguon thu hai (runningApplications) KHONG RO / rong -> khong chon mau am"];
            if (plan.haveFront) SC38PlanNoteFront(&plan, !running ? SC38_TRI_UNKNOWN : ([running containsObject:frontBid] ? SC38_TRI_YES : SC38_TRI_NO));

            NSMutableArray *others = [NSMutableArray array];
            id negApp = nil;
            for (id app in all)
            {
                if (SC38PlanShouldStop(&plan) || c.exhausted) break;
                NSString *b = SC38Str(SCGetObj(app, @"bundleIdentifier", c));
                SC38AppRec r;
                r.bundle = b.UTF8String;
                r.pid = SC38PidOfApp(app, NULL, c);
                r.inRunningList = (!running || !b) ? SC38_TRI_UNKNOWN : ([running containsObject:b] ? SC38_TRI_YES : SC38_TRI_NO);
                r.isApple = [b hasPrefix:@"com.apple."] ? 1 : 0;
                SC38Pick pk = SC38PlanFeed(&plan, &r);
                if (pk == SC38_PICK_OTHER) [others addObject:app];
                else if (pk == SC38_PICK_NEG) negApp = app;
            }
            SC38PlanFinish(&plan);
            if (c.exhausted) incomplete = YES;

            // Thu tu goi: phia truoc, cac app khac, mau am CUOI CUNG
            int nFront = plan.haveFront ? 1 : 0, nOther = (int)others.count;
            if (nFront) { [c.apps addObject:front]; [c.bids addObject:[NSString stringWithUTF8String:plan.frontBid]]; }
            for (int i = 0; i < nOther; i++) { [c.apps addObject:others[i]]; [c.bids addObject:[NSString stringWithUTF8String:plan.otherBid[i]]]; }
            if (plan.haveNeg && negApp) { [c.apps addObject:negApp]; [c.bids addObject:[NSString stringWithUTF8String:plan.negBid]]; }
            int n = (int)c.apps.count;
            for (int i = 0; i < n; i++) roles[i] = i < nFront ? SC38_ROLE_FRONT : i < nFront + nOther ? SC38_ROLE_OTHER : SC38_ROLE_NEG;
            c.roles = roles;

            [c.lines addObject:[NSString stringWithFormat:@"  chon mau: duyet %d app%s; phia truoc=%d, khac=%d/%d, am=%d%s%s; bo: khong bundle %d, trung %d, tien trinh KHONG RO %d, am thieu nguon %d",
                                plan.scanned, plan.truncated ? " (CAT vi gioi han, chua du mau)" : "", nFront, nOther, SC38_MAX_OTHER, plan.haveNeg,
                                plan.listContradict ? "; danh sach chay MAU THUAN" : "", plan.negDropped ? " (da bo mau am)" : "",
                                plan.rejNoBundle, plan.rejDup, plan.rejPidUnknown, plan.negNoEvidence]];

            if (!c.exhausted && n > 0)
            {
                nSamples = n; // da dien san (bo chay memset truoc khi goi); mau chua toi duoc tinh KHONG RO
                SC38RunPlan(roles, n, SC38Pre, SC38Measure, (__bridge void *)c, samples, &info);
                if (info.stopped)
                    [c.lines addObject:[NSString stringWithFormat:@"  DUNG sau mau %d vi BAT THUONG; %d mau khong goi", info.stoppedAfter + 1, info.notRun]];
                if (c.exhausted) incomplete = YES;
            }
        }
    }
    @catch (NSException *e)
    {
        incomplete = YES;
        [c.lines addObject:[NSString stringWithFormat:@"  LOI (khoi dang do): %@", e.name]];
    }

    unsigned flags = 0;
    SC38Verdict v = SC38_V_MOHO;
    if (ran) v = SC38BlockVerdict(samples, nSamples, plan.truncated, incomplete, &flags);
    else flags = SC38F_NO_FRONT | SC38F_NO_NEG | (incomplete ? SC38F_INCOMPLETE : 0);
    [c.lines addObject:[NSString stringWithFormat:@"  KET LUAN KHOI: %s [%s%s%s%s%s%s%s%s] so lan goi ung vien=%d, thao tac doc=%ld%s",
                        SC38VerdictName(v),
                        (flags & SC38F_NO_FRONT) ? "thieu app phia truoc; " : "", (flags & SC38F_NO_NEG) ? "thieu mau am; " : "",
                        (flags & SC38F_UNCLEAR) ? "co mau KHONG RO; " : "", (flags & SC38F_LECH) ? "co LECH; " : "",
                        (flags & SC38F_ANOMALY) ? "BAT THUONG; " : "", (flags & SC38F_STOPPED) ? "DA DUNG; " : "",
                        (flags & SC38F_TRUNC) ? "cat vi gioi han; " : "", (flags & SC38F_INCOMPLETE) ? "khoi dang do; " : "",
                        info.calls, (long)c.ops, c.exhausted ? " (HET NGAN SACH)" : ""]];
    [c.lines addObject:@"  Ghi chu: ket luan A can 2 khoi DU voi 2 app phia truoc KHAC nhau tren 2 cua so KHAC nhau. Khong suy ra goi YES / duong host an toan."];

    if (c.skips.count)
        [c.lines addObject:[NSString stringWithFormat:@"  KHONG RO, khong goi: %@%@", [c.skips.array componentsJoinedByString:@"; "],
                            c.skipExtra ? [NSString stringWithFormat:@" (+%lu muc khac)", (unsigned long)c.skipExtra] : @""]];

    NSString *block = [NSString stringWithFormat:@"[SplitCar] SC-038 DO KHO lan %d (chi doc, createPrimaryIfRequired:NO, khong mo khoa, khong yeu cau tao scene (y dinh, chua do); ket qua chi de tham khao):\n%@",
                       sRunNo, [c.lines componentsJoinedByString:@"\n"]];
    block = SCRedactString(block); // SC-038.3: loc TRUOC ca hai kenh
    NSLog(@"%@", block);
    SCFileLogWrite(block);
}

#endif // SC_SC038_CORE_ONLY
