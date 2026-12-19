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
    SC38Tri snapScene;      // NV-03A.1: anh truoc (tron ven) co scene cung bundle VA cung PID
    SC38Tri snapLive;       // NV-03A.1: anh truoc (tron ven) co client song cung bundle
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
    int rejNoScene, rejNegLive;     // NV-03A.1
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
        // NV-03A.1: mau khac chi khi anh scene doc lap TRUOC loi goi xac nhan co scene cung bundle + PID
        if (r->snapScene != SC38_TRI_YES) { p->rejNoScene++; return SC38_PICK_NONE; }
        SC38CopyBid(p->otherBid[p->nOther++], r->bundle);
        return SC38_PICK_OTHER;
    }
    if (r->pid == SC38_PID_NONE)
    {
        if (p->haveNeg || r->isApple) return SC38_PICK_NONE;
        if (r->inRunningList != SC38_TRI_NO || p->listContradict) { p->negNoEvidence++; return SC38_PICK_NONE; }
        // NV-03A.1: anh truoc co client song cung bundle -> mau thuan, khong nhan ung vien am nay
        if (r->snapLive == SC38_TRI_YES) { p->rejNegLive++; return SC38_PICK_NONE; }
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
    int frontStill;         // NV-03A.1 R2: mau phia truoc - anh sau (doc moi) van cho dung app nay hien thi, khong bi che
    SC38Tri negSeenLive;    // NV-03A.1 R3: anh sau loi goi nay co client song cua bundle mau am (YES = bang chung song)
} SC38Sample;

static inline SC38Outcome SC38Classify(const SC38Sample *s)
{
    // NV-03A.1 R3: anh sau co client song cua mau am -> bang chung song, giu bat ke vai tro/ngoai le
    if (s->called && s->negSeenLive == SC38_TRI_YES) return SC38_S_ANOMALY;
    if (s->role == SC38_ROLE_NEG)
    {
        if (s->notRun || s->precheckFail || !s->called) return SC38_N_UNCLEAR;
        // R2.2: bang chung song da doc duoc thi giu, ke ca khi getter sau do nem ngoai le
        if (s->negAfter == SC38_PID_OK || s->negClient == SC38_CLIENT_LIVE) return SC38_S_ANOMALY;
        if (s->threw) return SC38_N_UNCLEAR;
        if (s->negSeenLive != SC38_TRI_NO) return SC38_N_UNCLEAR; // R3: thieu anh sau -> chan DU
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
    if (s->role == SC38_ROLE_FRONT && !s->frontStill) return SC38_S_UNCLEAR; // R2: doi app / bi che / canh tranh / thieu anh
    return SC38_S_OK;
}

// NV-03A.1 R3b: hai co bang chung DOC LAP tren cung mau (khong de ket qua phan loai duy nhat che mat nhau).
// LECH xac thuc: cung dieu kien nhu SC38Classify (mau duong, da goi, PID on dinh, identity hop le) va co truong MISMATCH.
static inline int SC38SampleLechEvidence(const SC38Sample *s)
{
    if (s->role == SC38_ROLE_NEG || s->notRun || s->precheckFail || !s->called) return 0;
    if (!s->pidStable || !s->identityPresent || !s->identityTyped) return 0;
    for (int i = 0; i < 4; i++) if (s->f[i] == SC38_CMP_MISMATCH) return 1;
    return 0;
}
// Bang chung song cua mau am trong anh sau loi goi nay.
static inline int SC38SampleNegLiveEvidence(const SC38Sample *s) { return s->called && s->negSeenLive == SC38_TRI_YES; }

// Bo chay ke hoach: moi mau toi da MOT lan goi ung vien; kiem lai truoc khi goi; dung khi BAT THUONG.
// R2.1: pre thuc hien LAN DOC TRANG THAI CUOI truoc goi; chinh ket qua do vua la dieu kien goi (quyet dinh o
// day, theo vai tro) vua la du lieu "truoc" truyen cho meas. meas KHONG duoc doc lai truoc khi goi ung vien,
// va dat out->called = 1 dung luc cham ung vien.
typedef int (*SC38PreFn)(void *ctx, int i, SC38PidState *state, long long *pid); // 1 = lop/bundle con dung
typedef void (*SC38MeasureFn)(void *ctx, int i, SC38PidState before, long long pidBefore, SC38Sample *out);
typedef struct { int calls, stopped, stoppedAfter, notRun, precheckFail, frontStop; } SC38RunInfo;

// Trang thai o lan doc cuoi co cho phep goi ung vien voi vai tro nay khong.
// R4 (NV-03A.1): mau duong phai giu dung PID ky vong da chot khi chon mau (doi PID du van duong -> khong goi).
static inline int SC38PreAllows(SC38Role role, SC38PidState st, long long pid, long long expectedPid)
{
    if (role == SC38_ROLE_NEG) return st == SC38_PID_NONE;
    return st == SC38_PID_OK && SC38PidValid(pid) && SC38CmpPid(pid, expectedPid) == SC38_CMP_MATCH;
}

// expected[i]: PID da chot cho mau duong i (bo qua voi mau am).
// R4: mau phia truoc mat dieu kien (khong goi) hoac do xong khong dat -> dung moi lan goi tiep theo (khong goi vo ich).
static inline void SC38RunPlan(const SC38Role *roles, const long long *expected, int n, SC38PreFn pre, SC38MeasureFn meas, void *ctx, SC38Sample *out, SC38RunInfo *info)
{
    memset(info, 0, sizeof(*info));
    info->stoppedAfter = -1;
    for (int i = 0; i < n; i++) { memset(&out[i], 0, sizeof(out[i])); out[i].role = roles[i]; }
    for (int i = 0; i < n; i++)
    {
        if (info->stopped) { out[i].notRun = 1; info->notRun++; continue; }
        SC38PidState st = SC38_PID_UNKNOWN;
        long long pid = 0;
        if (!pre(ctx, i, &st, &pid) || !SC38PreAllows(roles[i], st, pid, expected[i]))
        {
            out[i].precheckFail = 1;
            info->precheckFail++;
            if (roles[i] == SC38_ROLE_FRONT) { info->stopped = 1; info->stoppedAfter = i; info->frontStop = 1; out[i].stoppedHere = 1; }
            continue;
        }
        meas(ctx, i, st, pid, &out[i]);
        out[i].role = roles[i];
        if (out[i].called) info->calls++; // chi dem lan thuc su cham ung vien
        SC38Outcome o = SC38Classify(&out[i]);
        if (o == SC38_S_ANOMALY) { info->stopped = 1; info->stoppedAfter = i; out[i].stoppedHere = 1; }
        else if (roles[i] == SC38_ROLE_FRONT && o != SC38_S_OK) { info->stopped = 1; info->stoppedAfter = i; info->frontStop = 1; out[i].stoppedHere = 1; }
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
        // R3b: LECH va bang chung song cua mau am ghi doc lap -> SAI kem BAT THUONG, khong mat co nao
        if (SC38SampleLechEvidence(&s[i])) fl |= SC38F_LECH;
        if (SC38SampleNegLiveEvidence(&s[i])) fl |= SC38F_ANOMALY;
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

// ===== NV-03A.1: anh scene doc lap, app phia truoc hai nguon, ghep scene truoc/sau (C thuan)
// Anh chi giu GIA TRI (khong giu doi tuong scene). Tron ven = moi phan tu deu doc duoc client (khac nil),
// bundle, PID va identifier hop le. Phan tu dau tien khong phan loai duoc -> dung, ghi ly do, KHONG suy tong so loi.

#define SC38_SNAP_MAX 200

typedef enum
{
    SC38_SNAP_OK = 0,       // tron ven (sau khi doc het)
    SC38_SNAP_UNREAD = 1,   // getter allScenes thieu / sai ABI
    SC38_SNAP_NIL = 2,      // allScenes doc duoc ra nil
    SC38_SNAP_BADTYPE = 3,  // kieu tap hop chua ho tro (chi ghi loai, khong suy keys/values)
    SC38_SNAP_TOOMANY = 4,  // > SC38_SNAP_MAX phan tu
    SC38_SNAP_ELEM = 5,     // mot phan tu khong phan loai duoc
    SC38_SNAP_BUDGET = 6,   // het ngan sach doc
    SC38_SNAP_EXC = 7,      // ngoai le
    SC38_SNAP_NOTTAKEN = 8  // chua chup
} SC38SnapStatus;

typedef enum
{
    SC38_EL_NONE = 0, SC38_EL_UNREAD = 1, SC38_EL_NILCLIENT = 2, SC38_EL_BADBUNDLE = 3,
    SC38_EL_BADPID = 4, SC38_EL_BADIDENT = 5,
    SC38_EL_THREW = 6   // NV-03A.2 sua tap trung: ngoai le khi xu ly phan tu (trung tinh, KHONG ket luan thieu API)
} SC38ElemStatus;

typedef struct
{
    char bundle[SC38_BID_MAX];
    long long pid;
    char ident[SC38_BID_MAX];
    int isApp;              // client la tien trinh ung dung (kiem lop that o ObjC); 1 chi khi isAppT == YES
    SC38Tri isAppT;         // R1: YES/NO/KHONG RO (lop client)
    SC38Tri mainDisplay;    // R1: scene tren man hinh chinh iPhone (displayIdentity.isMainDisplay)
    SC38Tri appRole;        // R1: settings dung lop scene ung dung (UIApplicationSceneSettings)
    SC38Tri fg, occluded;   // trang thai hien thi (anh co wantFg)
} SC38SnapEl;

typedef struct
{
    SC38SnapStatus status;
    int total;              // so phan tu tap hop bao cao
    int checked;            // so phan tu da phan loai xong
    SC38ElemStatus firstBad;
    int firstBadIndex;
    int fgIncomplete;       // co phan tu ung dung thieu trang thai hien thi, hoac khong kiem duoc lop ung dung
    int n;
    SC38SnapEl el[SC38_SNAP_MAX];
    // NV-03A.2 (P1-3, muc 9.1): duyet tiep sau loi dau. el[] van CHI gom phan tu truoc loi dau (quyet dinh A.1
    // khong doi). Vong 2 (R1): MOI LIVE da xac thuc (truoc hay sau loi dau) ghi NGAY vao vung bang chung xb[],
    // truoc moi thao tac co the nem - chi dung cho thong ke va chot dung anh sau (SC38SnapPostLive);
    // khong bao gio cho NO, khong tham gia chon mau.
    int visited;            // so phan tu da xet (moi trang thai)
    int scanAborted;        // dung doc giua chung (het ngan sach / ngoai le / loi tap hop)
    int nLive, nNil, nUnverified, nUnread; // thong ke theo trang thai (muc 3.1)
    int nx;
    char xb[SC38_SNAP_MAX][SC38_BID_MAX];
} SC38Snap;

// NV-03A.2 muc 3.1: trang thai phan tu, tach biet
typedef enum { SC38_ES_UNREAD = 0, SC38_ES_NIL = 1, SC38_ES_UNVERIFIED = 2, SC38_ES_LIVE = 3 } SC38ElemState;

static inline void SC38SnapBegin(SC38Snap *s, int total)
{
    memset(s, 0, sizeof(*s));
    s->total = total;
    s->firstBadIndex = -1;
    s->status = total > SC38_SNAP_MAX ? SC38_SNAP_TOOMANY : (total < 0 ? SC38_SNAP_BADTYPE : SC38_SNAP_OK);
}

// Danh dau that bai lan dau (giu ly do dau tien)
static inline void SC38SnapFail(SC38Snap *s, SC38SnapStatus st, SC38ElemStatus el, int idx)
{
    if (s->status != SC38_SNAP_OK) return;
    s->status = st;
    s->firstBad = el;
    s->firstBadIndex = idx;
}

// Them phan tu thu idx. Tra 1 neu hop le; 0 neu khong (anh thanh khong tron ven).
// R1: ban day du - phan loai lop client, man hinh, vai tro (moi truong co the KHONG RO)
static inline int SC38SnapPutEx(SC38Snap *s, int idx, const char *bundle, long long pid, const char *ident,
                                SC38Tri isApp, SC38Tri mainDisplay, SC38Tri appRole, SC38Tri fg, SC38Tri occ)
{
    if (s->status != SC38_SNAP_OK) return 0;
    if (s->n >= SC38_SNAP_MAX) { SC38SnapFail(s, SC38_SNAP_TOOMANY, SC38_EL_NONE, idx); return 0; }
    if (!SC38StrLenOK(bundle)) { SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_BADBUNDLE, idx); return 0; }
    if (!SC38PidValid(pid)) { SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_BADPID, idx); return 0; }
    if (!SC38StrLenOK(ident)) { SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_BADIDENT, idx); return 0; }
    SC38SnapEl *e = &s->el[s->n++];
    SC38CopyBid(e->bundle, bundle);
    e->pid = pid;
    SC38CopyBid(e->ident, ident);
    e->isAppT = isApp;
    e->isApp = isApp == SC38_TRI_YES ? 1 : 0;
    e->mainDisplay = mainDisplay;
    e->appRole = appRole;
    e->fg = fg;
    e->occluded = occ;
    // R1: moi phan tu (khong rieng app) thieu trang thai hien thi -> nguon 2 khong ket luan duoc
    if (fg == SC38_TRI_UNKNOWN || occ == SC38_TRI_UNKNOWN) s->fgIncomplete = 1;
    s->checked = idx + 1;
    return 1;
}

// Ban gon (dung trong test cu): isApp 1 = app da phan loai tren man hinh chinh, dung vai tro; 0 = da biet khong phai app
static inline int SC38SnapPut(SC38Snap *s, int idx, const char *bundle, long long pid, const char *ident, int isApp, SC38Tri fg, SC38Tri occ)
{
    return SC38SnapPutEx(s, idx, bundle, pid, ident, isApp ? SC38_TRI_YES : SC38_TRI_NO, SC38_TRI_YES,
                         isApp ? SC38_TRI_YES : SC38_TRI_NO, fg, occ);
}

// NV-03A.2: ghi nhan mot phan tu da xet (thong ke). Khong anh huong trang thai tron ven.
static inline void SC38SnapNoteState(SC38Snap *s, SC38ElemState st)
{
    s->visited++;
    if (st == SC38_ES_LIVE) s->nLive++;
    else if (st == SC38_ES_NIL) s->nNil++;
    else if (st == SC38_ES_UNVERIFIED) s->nUnverified++;
    else s->nUnread++;
}

// NV-03A.2 vong 2 (R1): ghi bang chung LIVE da xac thuc vao xb[] (moi vi tri). Tra 1 neu da ghi.
static inline int SC38SnapEvidenceLive(SC38Snap *s, const char *bundle, long long pid, const char *ident)
{
    if (!SC38StrLenOK(bundle) || !SC38PidValid(pid) || !SC38StrLenOK(ident)) return 0;
    if (s->nx >= SC38_SNAP_MAX) return 0;
    SC38CopyBid(s->xb[s->nx++], bundle);
    return 1;
}

// NV-03A.2 vong 2 (R1, R4): QUYET DINH ghi mot phan tu, dung chung giua ma that (SC38TakeSnap) va test.
// st = trang thai da doc; why = ly do khi khong phai LIVE. LIVE thieu truong -> UNVERIFIED (khong roi sang NIL).
// LIVE hop le: dem 1 lan, ghi bang chung NGAY. Tra 1 neu phan tu nam TRUOC loi dau va la LIVE -> nguoi goi doc
// trang thai hien thi roi SC38SnapPutEx (nhu A.1); tra 0 neu khong can doc them.
static inline int SC38SnapElem(SC38Snap *s, int idx, SC38ElemState st, SC38ElemStatus why, const char *b, long long pid, const char *ident)
{
    int before = s->status == SC38_SNAP_OK;
    if (st == SC38_ES_LIVE && (!SC38StrLenOK(b) || !SC38PidValid(pid) || !SC38StrLenOK(ident)))
    {
        st = SC38_ES_UNVERIFIED;
        why = !SC38StrLenOK(b) ? SC38_EL_BADBUNDLE : !SC38PidValid(pid) ? SC38_EL_BADPID : SC38_EL_BADIDENT;
    }
    SC38SnapNoteState(s, st);
    if (st != SC38_ES_LIVE) { SC38SnapFail(s, SC38_SNAP_ELEM, why, idx); return 0; }
    SC38SnapEvidenceLive(s, b, pid, ident);
    return before;
}

// Ngoai le khi xu ly MOT phan tu (khong phai loi duyet tap): phan tu thanh loi, duyet tiep.
// noted = phan tu da duoc dem trang thai truoc khi nem (khong dem hai lan).
static inline void SC38SnapElemThrew(SC38Snap *s, int idx, int noted)
{
    if (!noted) SC38SnapNoteState(s, SC38_ES_UNREAD);
    SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_THREW, idx);
}

// Dung doc giua chung (het ngan sach / loi duyet tap): giu loi dau, khong suy vang mat
static inline void SC38SnapAbort(SC38Snap *s, SC38SnapStatus st, int idx)
{
    s->scanAborted = 1;
    SC38SnapFail(s, st, SC38_EL_NONE, idx);
}

// Ket thuc: so phan tu da them phai bang so tap hop bao cao (tap doi trong luc duyet -> khong tron ven)
static inline void SC38SnapEnd(SC38Snap *s)
{
    if (s->status == SC38_SNAP_OK && s->n != s->total) SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_NONE, s->n);
}

static inline int SC38SnapComplete(const SC38Snap *s) { return s && s->status == SC38_SNAP_OK && s->n == s->total; }

// So phan tu co bundle client = b (moi PID). idxOut: chi so phan tu cuoi tim thay.
static inline int SC38SnapCount(const SC38Snap *s, const char *b, int *idxOut)
{
    int n = 0;
    if (idxOut) *idxOut = -1;
    if (!SC38StrLenOK(b)) return 0;
    for (int i = 0; i < s->n; i++)
        if (strcmp(s->el[i].bundle, b) == 0) { n++; if (idxOut) *idxOut = i; }
    return n;
}

static inline SC38Tri SC38SnapHasApp(const SC38Snap *s, const char *b, long long pid)
{
    if (!SC38SnapComplete(s) || !SC38StrLenOK(b) || !SC38PidValid(pid)) return SC38_TRI_UNKNOWN;
    for (int i = 0; i < s->n; i++)
        if (strcmp(s->el[i].bundle, b) == 0 && s->el[i].pid == pid) return SC38_TRI_YES;
    return SC38_TRI_NO;
}

static inline SC38Tri SC38SnapLive(const SC38Snap *s, const char *b)
{
    if (!SC38SnapComplete(s) || !SC38StrLenOK(b)) return SC38_TRI_UNKNOWN;
    return SC38SnapCount(s, b, NULL) ? SC38_TRI_YES : SC38_TRI_NO;
}

// NV-03A.1 R3a: CHI dung cho anh SAU loi goi. Bang chung duong da xac thuc (phan tu da ghi du: client khac nil,
// bundle, PID, identifier hop le) cua bundle b duoc giu ca khi phan tu sau do loi / het ngan sach / nem ngoai le.
// Vang mat (NO) van doi anh tron ven. Anh TRUOC van dung SC38SnapLive (khong doi tieu chi).
// NV-03A.2 muc 9.1 + vong 2 R1: nhan LIVE o vung bang chung (moi vi tri) -> khong phu thuoc thu tu loi/LIVE.
static inline SC38Tri SC38SnapPostLive(const SC38Snap *s, const char *b)
{
    if (!s || !SC38StrLenOK(b)) return SC38_TRI_UNKNOWN;
    if (SC38SnapCount(s, b, NULL)) return SC38_TRI_YES;
    for (int i = 0; i < s->nx; i++)
        if (strcmp(s->xb[i], b) == 0) return SC38_TRI_YES;
    return SC38SnapComplete(s) ? SC38_TRI_NO : SC38_TRI_UNKNOWN;
}

// NV-03A.2: da duyet het tap (khac "anh tron ven A.1"): moi phan tu da xet, khong dung giua chung.
static inline int SC38SnapFullyVisited(const SC38Snap *s)
{
    return s && s->status != SC38_SNAP_NOTTAKEN && s->status != SC38_SNAP_UNREAD && s->status != SC38_SNAP_NIL &&
           s->status != SC38_SNAP_BADTYPE && s->status != SC38_SNAP_TOOMANY && !s->scanAborted && s->total > 0 && s->visited == s->total;
}

// ---------------- NV-03A.2: quan sat quy app cho scene client nil (CHI THONG KE, khong ra quyet dinh) ----------------
// Chuoi getter (muc 3.2): FBScene.definition -> FBSSceneDefinition.clientIdentity -> FBSSceneClientIdentity.bundleIdentifier
typedef enum
{
    SC38_AS_OK = 0,          // buoc qua: getter co tren receiver that, dung chu ky, ket qua dung lop/hop le
    SC38_AS_ABSENT = 1,      // receiver DUNG lop, getter KHONG co (ke thua), khong forward -> xac nhan thieu
    SC38_AS_BADSIG = 2,      // getter co nhung sai chu ky
    SC38_AS_BADRECV = 3,     // receiver khong dung lop mong doi -> chua quan sat duoc
    SC38_AS_NILRES = 4,      // getter tra nil
    SC38_AS_BADRES = 5,      // ket qua sai lop / chuoi khong hop le
    SC38_AS_EXC = 6,         // ngoai le
    SC38_AS_BUDGET = 7,      // het ngan sach / bo qua de uu tien an toan
    SC38_AS_CONFLICT = 8,    // vong 2 R3: co method nhung receiver khong dap ung, hoac dap ung (forward) ma khong co method
    SC38_AS_N = 9
} SC38AttrStep;

typedef struct
{
    int step[3][SC38_AS_N]; // dem ket qua theo buoc
    int liveMatch, liveMismatch, liveUnread; // kiem cheo tren LIVE (muc 3.3)
    int nilAttr, nilUnattr;
    int nNilBid;
    char nilBid[SC38_SNAP_MAX][SC38_BID_MAX]; // bundle quy duoc cua scene NIL (chi dung de dem nhom, KHONG ghi log)
} SC38Attr;

// Ghi ket qua mot lan chay chuoi. lastStep: buoc dung lai (0..2), hoac 3 neu qua het. outcome: ket qua tai buoc dung.
static inline void SC38AttrNoteChain(SC38Attr *a, int lastStep, SC38AttrStep outcome)
{
    for (int k = 0; k < 3 && k < lastStep; k++) a->step[k][SC38_AS_OK]++;
    if (lastStep < 3 && (int)outcome >= 0 && outcome < SC38_AS_N) a->step[lastStep][outcome]++;
}

// Kiem cheo tren LIVE: attr = bundle qua definition (NULL neu khong quy duoc), cp = bundle qua clientProcess (da hop le)
static inline void SC38AttrNoteLive(SC38Attr *a, const char *attr, const char *cp)
{
    if (!SC38StrLenOK(attr) || !SC38StrLenOK(cp)) { a->liveUnread++; return; }
    if (strcmp(attr, cp) == 0) a->liveMatch++; else a->liveMismatch++;
}

static inline void SC38AttrNoteNil(SC38Attr *a, const char *attr)
{
    if (!SC38StrLenOK(attr)) { a->nilUnattr++; return; }
    a->nilAttr++;
    if (a->nNilBid < SC38_SNAP_MAX) SC38CopyBid(a->nilBid[a->nNilBid++], attr);
}

// Vong 2 R3: chot TRUOC moi lan gui, tren receiver that: dap ung + co method + encoding DUNG NGUYEN VAN ho so (@16@0:8).
// Mau thuan / forward -> khong goi, khong ket luan thieu. THIEU chi khi khong method VA khong dap ung.
static inline SC38AttrStep SC38AttrGate(int hasMethod, int responds, const char *enc)
{
    if (!hasMethod && !responds) return SC38_AS_ABSENT;
    if (!hasMethod || !responds) return SC38_AS_CONFLICT;
    if (!enc || strcmp(enc, "@16@0:8") != 0) return SC38_AS_BADSIG;
    return SC38_AS_OK;
}

// Vong 2 R2 + sua tap trung (quyet dinh anh Dat 19/12/2026): chi dung ngan sach CHUNG MINH DUOC LA DU.
// Moi anh sau doc lai allScenes, co the toi SC38_SNAP_MAX phan tu -> khi anh truoc CON co the tron ven thi khong co
// ngan sach nao chung minh duoc la du (4 x 200 x 10 > tran) -> KHONG quan sat. Chi quan sat khi anh truoc DA co loi
// dau: khi do ung vien khong the duoc goi (SC38ShouldCall can anh tron), khong co anh sau; du tru = phan con lai
// cua anh truoc + chi phi co dinh + chon mau. Hang so la can tren theo ma.
#define SC38_OBS_ELEM_WORST   10  // moi phan tu anh (that: toi da 9 luot doc voi trang thai hien thi)
#define SC38_OBS_FIXED_WORST  24  // allScenes + nguon 1 + ngoai le mot chieu + PID front (that: <= 12)
#define SC38_OBS_APP_WORST     4  // moi app khi chon mau (that: bundle 1 + processState 1 + pid 1)
#define SC38_OBS_CHAIN_COST    6  // chuoi quy app: 3 buoc x (kiem + goi)
// Du tru khi anh truoc da co loi dau (khong con lan goi / anh sau).
static inline long SC38ObsReserve(int remaining)
{
    if (remaining < 0) remaining = 0;
    return (long)remaining * SC38_OBS_ELEM_WORST + SC38_OBS_FIXED_WORST +
           (long)SC38_SCAN_MAX * SC38_OBS_APP_WORST + (SC38_SCAN_MAX + 1);
}
static inline int SC38ObsAllowed(long ops, long opsMax, int remaining, int preFailed)
{
    if (!preFailed) return 0; // con kha nang goi -> moi anh sau co the toi 200 phan tu -> khong chung minh duoc du
    return ops + SC38ObsReserve(remaining) + SC38_OBS_CHAIN_COST <= opsMax;
}

static inline int SC38AttrChainConfirmed(const SC38Attr *a)
{
    return a->step[0][SC38_AS_OK] > 0 && a->step[1][SC38_AS_OK] > 0 && a->step[2][SC38_AS_OK] > 0;
}
static inline int SC38AttrAbsentConfirmed(const SC38Attr *a)
{
    return a->step[0][SC38_AS_ABSENT] > 0 || a->step[1][SC38_AS_ABSENT] > 0 || a->step[2][SC38_AS_ABSENT] > 0;
}

// Muc 9.3. Dieu kien dung uu tien hon thong ke.
typedef enum { SC38_AV_THIEU = 0, SC38_AV_DU = 1, SC38_AV_DUNG = 2 } SC38AttrVerdict;
static inline SC38AttrVerdict SC38AttrDecide(const SC38Attr *a, const SC38Snap *pre)
{
    if (!a) return SC38_AV_THIEU;
    if (a->liveMismatch > 0 || SC38AttrAbsentConfirmed(a)) return SC38_AV_DUNG;
    if (SC38SnapFullyVisited(pre) && SC38AttrChainConfirmed(a) && a->liveMatch >= 1 && a->nilAttr >= 1) return SC38_AV_DU;
    return SC38_AV_THIEU;
}

// Muc 9.4: nhom cua mot NIL da quy, moi NIL vao DUNG MOT nhom theo thu tu; chi so khi co moc.
// front: front DA NHAN (NULL neu chua); src1: bundle nguon 1 (chi dung khi front chua nhan); neg/oth: mau da chot.
typedef enum { SC38_AG_FRONT = 0, SC38_AG_SRC1 = 1, SC38_AG_NEG = 2, SC38_AG_OTHER = 3, SC38_AG_APPLE = 4, SC38_AG_REST = 5, SC38_AG_N = 6 } SC38AttrGroup;
static inline SC38AttrGroup SC38AttrGroupOf(const char *b, const char *front, const char *src1, const char *neg,
                                            const char (*oth)[SC38_BID_MAX], int nOth)
{
    if (SC38StrLenOK(front) && strcmp(b, front) == 0) return SC38_AG_FRONT;
    if (!SC38StrLenOK(front) && SC38StrLenOK(src1) && strcmp(b, src1) == 0) return SC38_AG_SRC1;
    if (SC38StrLenOK(neg) && strcmp(b, neg) == 0) return SC38_AG_NEG;
    for (int i = 0; i < nOth; i++) if (SC38StrLenOK(oth[i]) && strcmp(b, oth[i]) == 0) return SC38_AG_OTHER;
    if (strncmp(b, "com.apple.", 10) == 0) return SC38_AG_APPLE;
    return SC38_AG_REST;
}
// Nhom co moc so sanh khong (khong co moc -> "khong ap dung", khong don vao "khac")
static inline int SC38AttrGroupApplicable(SC38AttrGroup g, const char *front, const char *src1, const char *neg, int nOth)
{
    switch (g)
    {
        case SC38_AG_FRONT: return SC38StrLenOK(front) ? 1 : 0;
        case SC38_AG_SRC1: return (!SC38StrLenOK(front) && SC38StrLenOK(src1)) ? 1 : 0;
        case SC38_AG_NEG: return SC38StrLenOK(neg) ? 1 : 0;
        case SC38_AG_OTHER: return nOth > 0;
        default: return 1;
    }
}

// Nguon 2 cho app phia truoc: phan tu ung dung, hien thi (fg) va khong bi che. Can anh tron ven va du trang thai hien thi.
typedef enum { SC38_FG2_UNKNOWN = 0, SC38_FG2_ZERO = 1, SC38_FG2_UNIQUE = 2, SC38_FG2_MULTI = 3 } SC38Fg2;

static inline SC38Fg2 SC38SnapForeground(const SC38Snap *s, int *idxOut)
{
    if (idxOut) *idxOut = -1;
    if (!SC38SnapComplete(s) || s->fgIncomplete) return SC38_FG2_UNKNOWN;
    int found = -1;
    for (int i = 0; i < s->n; i++)
    {
        const SC38SnapEl *e = &s->el[i];
        if (e->fg != SC38_TRI_YES || e->occluded != SC38_TRI_NO) continue; // khong hien thi
        // R1: phan tu dang hien thi phai phan loai du (lop, man hinh, vai tro); chua ro -> canh tranh khong loai duoc
        if (e->isAppT == SC38_TRI_UNKNOWN || e->mainDisplay == SC38_TRI_UNKNOWN || e->appRole == SC38_TRI_UNKNOWN) return SC38_FG2_UNKNOWN;
        if (e->isAppT != SC38_TRI_YES || e->mainDisplay != SC38_TRI_YES || e->appRole != SC38_TRI_YES) continue; // da loai tru ro
        if (found < 0) { found = i; continue; }
        // ung vien canh tranh: khac bundle, hoac cung bundle nhung khac PID
        if (strcmp(s->el[found].bundle, e->bundle) != 0 || s->el[found].pid != e->pid) return SC38_FG2_MULTI;
    }
    if (found < 0) return SC38_FG2_ZERO;
    if (idxOut) *idxOut = found;
    return SC38_FG2_UNIQUE;
}

typedef enum { SC38_SRC1_UNKNOWN = 0, SC38_SRC1_NIL = 1, SC38_SRC1_APP = 2 } SC38Src1;
typedef enum
{
    SC38_FRONT_NONE = 0,       // ca hai xac nhan khong co (getter nil that, nguon 2 = 0)
    SC38_FRONT_TWO = 1,        // hai nguon hop le dong thuan (bundle + PID)
    SC38_FRONT_ONE_TESTER = 2, // ngoai le mot chieu: getter nil that, nguon 2 du cho dung 1 app; can doi chung nguoi thu
    SC38_FRONT_CONFLICT = 3,   // hai nguon mau thuan
    SC38_FRONT_UNKNOWN = 4     // thieu / khong hop le / nhieu ung vien
} SC38FrontMode;

static inline SC38FrontMode SC38FrontDecide(SC38Src1 s1, const char *b1, long long p1, SC38Fg2 s2, const char *b2, long long p2)
{
    if (s1 == SC38_SRC1_UNKNOWN || s2 == SC38_FG2_UNKNOWN || s2 == SC38_FG2_MULTI) return SC38_FRONT_UNKNOWN;
    if (s1 == SC38_SRC1_APP)
    {
        if (!SC38StrLenOK(b1) || !SC38PidValid(p1)) return SC38_FRONT_UNKNOWN;
        if (s2 == SC38_FG2_ZERO) return SC38_FRONT_CONFLICT;
        return (SC38CmpStr(b1, b2) == SC38_CMP_MATCH && SC38CmpPid(p1, p2) == SC38_CMP_MATCH) ? SC38_FRONT_TWO : SC38_FRONT_CONFLICT;
    }
    if (s2 == SC38_FG2_ZERO) return SC38_FRONT_NONE;
    return (SC38StrLenOK(b2) && SC38PidValid(p2)) ? SC38_FRONT_ONE_TESTER : SC38_FRONT_UNKNOWN;
}

// R2: sau loi goi mau phia truoc, anh sau doc moi (co trang thai hien thi) van cho dung app nay, cung PID
static inline int SC38FrontStill(const SC38Snap *post, const char *bid, long long pid)
{
    int idx = -1;
    if (SC38SnapForeground(post, &idx) != SC38_FG2_UNIQUE || idx < 0) return 0;
    return SC38CmpStr(post->el[idx].bundle, bid) == SC38_CMP_MATCH && SC38CmpPid(post->el[idx].pid, pid) == SC38_CMP_MATCH;
}

static inline int SC38FrontAccepted(SC38FrontMode m) { return m == SC38_FRONT_TWO || m == SC38_FRONT_ONE_TESTER; }

// Chi goi ung vien khi da co doi chung hop le: anh truoc tron ven, co app phia truoc duoc nhan, co mau am.
static inline int SC38ShouldCall(const SC38Snap *pre, int haveFront, int haveNeg)
{
    return SC38SnapComplete(pre) && haveFront && haveNeg;
}

// Ghep scene duy nhat bang anh truoc + anh sau DOC MOI (khong dung lai gia tri cu theo con tro).
// MATCH chi khi: ca hai anh tron ven; moi anh dung 1 phan tu cung bundle (moi PID); identifier hai anh trung nhau
// va trung scene cua handle; PID hai anh trung PID app.
static inline SC38Cmp SC38SceneBind(const SC38Snap *pre, const SC38Snap *post, const char *bid, long long pid, const char *handleIdent, SC38Multi *multiOut)
{
    if (multiOut) *multiOut = SC38_MULTI_UNKNOWN;
    if (!SC38SnapComplete(post)) return SC38_CMP_UNKNOWN;
    int ip = -1, iq = -1;
    int np = SC38SnapCount(post, bid, &ip);
    if (multiOut) *multiOut = np == 0 ? SC38_MULTI_ZERO : np == 1 ? SC38_MULTI_ONE : SC38_MULTI_MANY;
    if (!SC38SnapComplete(pre) || np != 1) return SC38_CMP_UNKNOWN;
    if (SC38SnapCount(pre, bid, &iq) != 1) return SC38_CMP_UNKNOWN;
    const SC38SnapEl *a = &pre->el[iq], *b = &post->el[ip];
    if (SC38CmpStr(a->ident, b->ident) != SC38_CMP_MATCH || SC38CmpStr(b->ident, handleIdent) != SC38_CMP_MATCH) return SC38_CMP_UNKNOWN;
    if (SC38CmpPid(a->pid, pid) != SC38_CMP_MATCH || SC38CmpPid(b->pid, pid) != SC38_CMP_MATCH) return SC38_CMP_UNKNOWN;
    return SC38_CMP_MATCH;
}

static inline const char *SC38SnapStatusName(SC38SnapStatus st)
{
    switch (st)
    {
        case SC38_SNAP_OK: return "TRON VEN";
        case SC38_SNAP_UNREAD: return "getter thieu/sai ABI";
        case SC38_SNAP_NIL: return "nil";
        case SC38_SNAP_BADTYPE: return "kieu tap hop chua ho tro";
        case SC38_SNAP_TOOMANY: return "vuot tran phan tu";
        case SC38_SNAP_ELEM: return "phan tu khong phan loai duoc";
        case SC38_SNAP_BUDGET: return "het ngan sach";
        case SC38_SNAP_EXC: return "ngoai le";
        default: return "chua chup";
    }
}

static inline const char *SC38ElemName(SC38ElemStatus e)
{
    switch (e)
    {
        case SC38_EL_UNREAD: return "getter thieu/sai ABI";
        case SC38_EL_NILCLIENT: return "client nil";
        case SC38_EL_BADBUNDLE: return "bundle client khong hop le";
        case SC38_EL_BADPID: return "PID client khong hop le";
        case SC38_EL_BADIDENT: return "identifier khong hop le";
        case SC38_EL_THREW: return "ngoai le / khong doc duoc";
        default: return "-";
    }
}

static inline const char *SC38FrontModeName(SC38FrontMode m)
{
    switch (m)
    {
        case SC38_FRONT_TWO: return "HAI NGUON KHOP";
        case SC38_FRONT_ONE_TESTER: return "MOT NGUON + DOI CHUNG NGUOI THU (getter nil that; can doi chieu app da ghi truoc)";
        case SC38_FRONT_NONE: return "KHONG CO app phia truoc (ca hai nguon)";
        case SC38_FRONT_CONFLICT: return "MAU THUAN giua hai nguon";
        default: return "KHONG RO";
    }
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
        // NV-03A.2 vong 2 R5: khi diagDryRun BAT, danh 10 dong cua tran 100 cho metadata/thong ke A.2 (khoi do kho).
        // OFF: giu nguyen 100 dong nhu nen.
        const int kMaxLines = SCHookEnabled(kSCDiagDryRun) ? 90 : 100;
        static const int kMaxProcLines = 15;
        static const int kMaxFgLines = 10; // NV-03A.1: getter hien thi/client cho nguon 2 app phia truoc (nam trong tran 100)
        NSMutableArray<NSString *> *cand = [NSMutableArray array], *proc = [NSMutableArray array], *rest = [NSMutableArray array], *fgl = [NSMutableArray array];

        // kind: 0 scene/identity; 1 + running/process; 2 chi foreground/occluded/settings/clientProcess
        void (^dumpClass)(Class, NSString *, int) = ^(Class cls, NSString *label, int kind) {
            BOOL wantProc = kind == 1;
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
                    if (kind == 2)
                    {
                        if ([low containsString:@"foreground"] || [low containsString:@"occluded"] || [low containsString:@"maindisplay"] ||
                            [sel isEqualToString:@"displayIdentity"] || [sel isEqualToString:@"settings"] || [sel isEqualToString:@"clientProcess"])
                            [fgl addObject:line];
                        continue;
                    }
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
            dumpClass(c, @(class_getName(c)), 0);
        for (NSString *name in @[@"SBApplication", @"SBApplicationController", @"SBApplicationSceneHandleRequest", @"FBSSceneIdentity"])
        {
            Class c = objc_getClass(name.UTF8String);
            BOOL wantProc = [name isEqualToString:@"SBApplication"] || [name isEqualToString:@"SBApplicationController"];
            if (c) dumpClass(c, name, wantProc ? 1 : 0); else [rest addObject:[NSString stringWithFormat:@"  (khong co class %@)", name]];
        }
        for (NSString *name in @[@"FBScene", @"FBSSceneSettings", @"FBSDisplayIdentity", @"FBApplicationProcess", @"UIApplicationSceneSettings"])
        {
            Class c = objc_getClass(name.UTF8String);
            if (c) dumpClass(c, name, 2); else [fgl addObject:[NSString stringWithFormat:@"  (khong co class %@)", name]];
        }
        [fgl sortUsingSelector:@selector(compare:)];

        static const int kMaxCandLines = 5;
        int candShown = (int)MIN((NSUInteger)kMaxCandLines, cand.count);
        NSMutableArray<NSString *> *lines = [NSMutableArray arrayWithArray:[cand subarrayWithRange:NSMakeRange(0, candShown)]];
        int procShown = (int)MIN((NSUInteger)kMaxProcLines, proc.count);
        if (procShown) [lines addObject:@"  -- running/process (SBApplication, SBApplicationController):"];
        [lines addObjectsFromArray:[proc subarrayWithRange:NSMakeRange(0, procShown)]];
        int fgShown = (int)MIN((NSUInteger)kMaxFgLines, fgl.count);
        if (fgShown) [lines addObject:@"  -- hien thi (FBScene, FBSSceneSettings, FBSDisplayIdentity, FBApplicationProcess, UIApplicationSceneSettings):"];
        [lines addObjectsFromArray:[fgl subarrayWithRange:NSMakeRange(0, fgShown)]];
        if (rest.count) [lines addObject:@"  -- scene/identity:"];
        int room = kMaxLines - (int)lines.count;
        int restShown = room > 0 ? (int)MIN((NSUInteger)room, rest.count) : 0;
        [lines addObjectsFromArray:[rest subarrayWithRange:NSMakeRange(0, restShown)]];
        int skipProc = (int)proc.count - procShown, skipRest = (int)rest.count - restShown, skipCand = (int)cand.count - candShown, skipFg = (int)fgl.count - fgShown;

        NSString *block = [NSString stringWithFormat:@"[SplitCar] CHAN DOAN SC-038: method co 'scene'/'identity' (+ 'running'/'process' cua SBApplication*) (%lu dong, tran %d; ung vien giu toi da %d; bo %d dong ung vien, %d dong scene/identity, %d dong running/process, %d dong hien thi; chi doc metadata, khong goi):\n%@",
                           (unsigned long)lines.count, kMaxLines, kMaxCandLines, skipCand, skipRest, skipProc, skipFg,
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
@property (nonatomic) const SC38Snap *preSnap;                     // NV-03A.1: anh scene truoc loi goi (chi gia tri)
@property (nonatomic) const long long *expected;                   // NV-03A.1 R4: PID ky vong theo mau (mang tren stack)
@property (nonatomic, strong) NSString *negBid;                    // NV-03A.1 R3: bundle mau am da chot (nil neu khong co)
@property (nonatomic, strong) NSMutableArray *attrRecv;            // NV-03A.2: lop receiver that + chu ky da do cho 3 buoc (metadata dich danh)
@property (nonatomic, strong) NSMutableArray *attrAbsent;          // NV-03A.2 vong 2 R5: lop receiver noi xac nhan THIEU (gay DUNG)
@property (nonatomic) NSInteger rejected;                          // vong 2 R2: so lan doc bi tu choi vi tran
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
    // NV-03A.2 vong 2 R2: lan bi tu choi vi tran khong tinh vao bo dem thuc doc
    if (c.ops + 1 > kSC38OpsMax) { c.exhausted = YES; c.rejected++; return NO; }
    c.ops++;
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

// NV-03A.2 muc 3.2: chay chuoi quy app tren DUNG receiver. Tra bundle hop le hoac nil; ghi buoc dung vao a.
// Khong tach bundle tu identifier, khong dung app ghi truoc / clientHandle / ket qua ung vien.
// Vong 2: R2 - chi khi ngan sach du chung minh duoc (SC38ObsAllowed); R3 - chot SC38AttrGate truoc MOI lan gui.
static NSString *SC38AttrBundle(id sc, SC38Ctx *c, SC38Attr *a, const SC38Snap *snap)
{
    static const char *sels[3] = {"definition", "clientIdentity", "bundleIdentifier"};
    static const char *recvNames[3] = {"FBScene", "FBSSceneDefinition", "FBSSceneClientIdentity"};
    if (c.exhausted || !SC38ObsAllowed(c.ops, kSC38OpsMax, snap->total - snap->visited, snap->status != SC38_SNAP_OK))
    {
        SC38AttrNoteChain(a, 0, SC38_AS_BUDGET);
        return nil;
    }
    id o = sc;
    for (int k = 0; k < 3; k++)
    {
        @try
        {
            Class rc = NSClassFromString(@(recvNames[k]));
            if (!rc || !o || ![o isKindOfClass:rc]) { SC38AttrNoteChain(a, k, SC38_AS_BADRECV); return nil; }
            c.ops++;
            SEL sel = sel_registerName(sels[k]);
            Method m = class_getInstanceMethod(object_getClass(o), sel);
            BOOL responds = [o respondsToSelector:sel];
            const char *enc = m ? method_getTypeEncoding(m) : NULL;
            SC38AttrStep gate = SC38AttrGate(m != NULL, responds, enc);
            if (c.attrRecv && [c.attrRecv[k] isKindOfClass:[NSNull class]])
                c.attrRecv[k] = [NSString stringWithFormat:@"-[%s %s] %s%s", object_getClassName(o), sels[k], m ? (enc ?: "?") : "KHONG CO method",
                                 responds ? "" : " (khong dap ung)"];
            if (gate == SC38_AS_ABSENT && c.attrAbsent && [c.attrAbsent[k] isKindOfClass:[NSNull class]])
                c.attrAbsent[k] = @(object_getClassName(o));
            if (gate != SC38_AS_OK) { SC38AttrNoteChain(a, k, gate); return nil; }
            c.ops++;
            id r = ((id (*)(id, SEL))objc_msgSend)(o, sel);
            if (!r) { SC38AttrNoteChain(a, k, SC38_AS_NILRES); return nil; }
            if (k < 2)
            {
                Class nc = NSClassFromString(@(recvNames[k + 1]));
                if (!nc || ![r isKindOfClass:nc]) { SC38AttrNoteChain(a, k, SC38_AS_BADRES); return nil; }
                o = r;
                continue;
            }
            NSString *b = SC38Str(r);
            if (!b) { SC38AttrNoteChain(a, k, SC38_AS_BADRES); return nil; }
            SC38AttrNoteChain(a, 3, SC38_AS_OK);
            return b;
        }
        @catch (NSException *e) { (void)e; SC38AttrNoteChain(a, k, SC38_AS_EXC); return nil; }
    }
    return nil;
}

// NV-03A.1: chup anh allScenes thanh GIA TRI (bundle, PID, identifier client; trang thai hien thi neu wantFg).
// Khong giu doi tuong scene. Moi lan doc tinh vao ngan sach chung (khong nang tran).
// NV-03A.2 (muc 3.1, 3.4, 9.1): DUYET TIEP sau loi phan tu trong ngan sach. el[] chi gom phan tu truoc loi dau
// (quyet dinh A.1 khong doi); LIVE sau loi dau -> vung bo sung (SC38SnapExtraLive). Het ngan sach / ngoai le ->
// dung doc (scanAborted), khong suy vang mat. attr != NULL (chi anh truoc): chay chuoi quy app cho NIL va kiem
// cheo tren LIVE - CHI THONG KE.
static void SC38TakeSnap(id manager, SC38Snap *snap, BOOL wantFg, SC38Ctx *c, NSString **typeOut, NSString **badClassOut, SC38Attr *attr)
{
    SC38SnapBegin(snap, 0);
    snap->status = SC38_SNAP_NOTTAKEN;
    if (typeOut) *typeOut = nil;
    if (badClassOut) *badClassOut = nil;
    @try
    {
        int st = 0;
        id all = SC38Get(manager, @"allScenes", c, &st);
        if (!st) { snap->status = c.exhausted ? SC38_SNAP_BUDGET : SC38_SNAP_UNREAD; return; }
        if (!all) { snap->status = SC38_SNAP_NIL; return; }
        if (typeOut) *typeOut = @(object_getClassName(all));
        if (![all isKindOfClass:[NSArray class]] && ![all isKindOfClass:[NSSet class]]) { snap->status = SC38_SNAP_BADTYPE; return; }
        SC38SnapBegin(snap, (int)[(NSArray *)all count]);
        if (snap->status != SC38_SNAP_OK) return;
        Class appCls = NSClassFromString(@"FBApplicationProcess");
        int idx = 0;
        for (id sc in (id<NSFastEnumeration>)all)
        {
            if (c.exhausted) { SC38SnapAbort(snap, SC38_SNAP_BUDGET, idx); break; }
            BOOL noted = NO, budgetStop = NO;
            // Vong 2 R1: ngoai le cua MOT phan tu -> phan tu loi, duyet tiep; bang chung LIVE da ghi khong mat.
            @try
            {
                int s1 = 0, s2 = 0, s3 = 0;
                BOOL before = snap->status == SC38_SNAP_OK;
                id cp = SC38Get(sc, @"clientProcess", c, &s1);
                if (!s1)
                {
                    if (c.exhausted) budgetStop = YES;
                    else { SC38SnapElem(snap, idx, SC38_ES_UNREAD, SC38_EL_UNREAD, NULL, 0, NULL); noted = YES; }
                    if (badClassOut && before && !budgetStop) *badClassOut = @(object_getClassName(sc));
                }
                else if (!cp)
                {
                    // NIL: client doc duoc ra nil. Khong PID, khong bang chung song.
                    SC38SnapElem(snap, idx, SC38_ES_NIL, SC38_EL_NILCLIENT, NULL, 0, NULL);
                    noted = YES;
                    if (badClassOut && before) *badClassOut = @(object_getClassName(sc));
                    if (attr) SC38AttrNoteNil(attr, SC38AttrBundle(sc, c, attr, snap).UTF8String);
                }
                else
                {
                    id b = SC38Get(cp, @"bundleIdentifier", c, &s2);
                    long long pid = SC38PidOfProcess(cp, c);
                    id ident = SC38Get(sc, @"identifier", c, &s3);
                    if (c.exhausted) budgetStop = YES;
                    else
                    {
                        NSString *bs = SC38Str(b), *is = SC38Str(ident);
                        BOOL readOK = s2 && s3;
                        int readMore = SC38SnapElem(snap, idx, readOK ? SC38_ES_LIVE : SC38_ES_UNVERIFIED, SC38_EL_UNREAD,
                                                    bs.UTF8String, pid, is.UTF8String);
                        noted = YES;
                        BOOL isLive = readOK && bs && is && SC38PidValid(pid);
                        if (!isLive && badClassOut && before) *badClassOut = [NSString stringWithFormat:@"%s/%s", object_getClassName(sc), object_getClassName(cp)];
                        if (isLive && attr) SC38AttrNoteLive(attr, SC38AttrBundle(sc, c, attr, snap).UTF8String, bs.UTF8String); // kiem cheo, chi dem
                        if (readMore)
                        {
                            // R1: phan loai lop client (YES/NO/KHONG RO), va voi anh co wantFg: trang thai hien thi cua MOI phan tu;
                            // phan tu dang hien thi con doc man hinh (displayIdentity.isMainDisplay) va vai tro (lop settings).
                            SC38Tri isApp = !appCls ? SC38_TRI_UNKNOWN : ([cp isKindOfClass:appCls] ? SC38_TRI_YES : SC38_TRI_NO);
                            SC38Tri fg = SC38_TRI_UNKNOWN, occ = SC38_TRI_UNKNOWN, mainD = SC38_TRI_UNKNOWN, role = SC38_TRI_UNKNOWN;
                            if (wantFg)
                            {
                                int s4 = 0;
                                id settings = SC38Get(sc, @"settings", c, &s4);
                                if (s4 && settings)
                                {
                                    if (SCSigOK(settings, @"isForeground", @"B@:", c)) fg = objcInvokeT(settings, @"isForeground", BOOL) ? SC38_TRI_YES : SC38_TRI_NO;
                                    if (SCSigOK(settings, @"isOccluded", @"B@:", c)) occ = objcInvokeT(settings, @"isOccluded", BOOL) ? SC38_TRI_YES : SC38_TRI_NO;
                                    if (fg == SC38_TRI_YES && occ == SC38_TRI_NO)
                                    {
                                        Class roleCls = NSClassFromString(@"UIApplicationSceneSettings");
                                        role = !roleCls ? SC38_TRI_UNKNOWN : ([settings isKindOfClass:roleCls] ? SC38_TRI_YES : SC38_TRI_NO);
                                        id disp = SCGetObj(settings, @"displayIdentity", c);
                                        if (disp && SCSigOK(disp, @"isMainDisplay", @"B@:", c))
                                            mainD = objcInvokeT(disp, @"isMainDisplay", BOOL) ? SC38_TRI_YES : SC38_TRI_NO;
                                    }
                                }
                            }
                            if (!SC38SnapPutEx(snap, idx, bs.UTF8String, pid, is.UTF8String, isApp, mainD, role, fg, occ) && badClassOut)
                                *badClassOut = [NSString stringWithFormat:@"%s/%s", object_getClassName(sc), object_getClassName(cp)];
                        }
                    }
                }
            }
            @catch (NSException *e)
            {
                (void)e;
                SC38SnapElemThrew(snap, idx, noted);
                if (badClassOut && !*badClassOut) *badClassOut = @(object_getClassName(sc));
            }
            if (budgetStop) { SC38SnapAbort(snap, SC38_SNAP_BUDGET, idx); break; }
            idx++;
        }
        SC38SnapEnd(snap);
    }
    @catch (NSException *e)
    {
        (void)e;
        // loi duyet tap (khong phai mot phan tu): dung doc, giu loi dau va bang chung da ghi
        SC38SnapAbort(snap, SC38_SNAP_EXC, snap->visited);
        if (snap->status == SC38_SNAP_NOTTAKEN) snap->status = SC38_SNAP_EXC;
    }
}

static NSString *SC38SnapLine(const char *label, const SC38Snap *s, NSString *type, NSString *badClass)
{
    NSString *base = [NSString stringWithFormat:@"  %s: %s; kieu=%@; bao cao %d phan tu, da phan loai %d", label, SC38SnapStatusName(s->status),
                      type ?: @"-", s->total, s->checked];
    if (s->firstBadIndex >= 0 || s->status == SC38_SNAP_ELEM)
        base = [base stringByAppendingFormat:@"; ly do dau tien tai phan tu %d: %s (lop %@)", s->firstBadIndex + 1, SC38ElemName(s->firstBad), badClass ?: @"-"];
    if (s->fgIncomplete) base = [base stringByAppendingString:@"; trang thai hien thi KHONG du"];
    return base;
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
        if (!SC38PreAllows(c.roles[i], *stOut, *pidOut, c.expected[i]))
            [c.lines addObject:[NSString stringWithFormat:@"  [mau %d] %@ KHONG goi: trang thai tien trinh o lan doc cuoi %s (thieu bang chung)", i + 1, SCStr(bid),
                                *stOut == SC38_PID_OK ? (c.roles[i] == SC38_ROLE_NEG ? "co tien trinh" : "co tien trinh nhung PID khac PID da chot") : *stOut == SC38_PID_NONE ? "khong co tien trinh" : "KHONG RO"]];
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

        if (role == SC38_ROLE_NEG) s->negClient = client;

        // NV-03A.1: anh sau DOC MOI cho MOI mau (khong dung gia tri cu theo con tro).
        // - Mau duong: ghep scene duy nhat voi anh truoc + handle.
        // - Mau phia truoc (R2): anh sau co trang thai hien thi; app van dung 1, cung PID, khong bi che.
        // - Moi mau (R3): client song cua bundle mau am trong anh sau = bang chung song.
        // R5: giai phong trong @finally.
        SC38Snap *post = (SC38Snap *)calloc(1, sizeof(SC38Snap));
        NSString *postLine = nil;
        s->negSeenLive = c.negBid ? SC38_TRI_UNKNOWN : SC38_TRI_NO;
        if (post)
        {
            @try
            {
                NSString *postType = nil, *postBad = nil;
                SC38TakeSnap(c.manager, post, role == SC38_ROLE_FRONT, c, &postType, &postBad, NULL);
                if (c.negBid) s->negSeenLive = SC38SnapPostLive(post, c.negBid.UTF8String); // R3a
                if (role != SC38_ROLE_NEG)
                    s->uniqueScene = SC38SceneBind(c.preSnap, post, bid.UTF8String, pidAfter, sIdent.UTF8String, &s->multi);
                if (role == SC38_ROLE_FRONT) s->frontStill = SC38FrontStill(post, bid.UTF8String, pidAfter);
                if (!SC38SnapComplete(post)) postLine = SC38SnapLine("    anh sau", post, postType, postBad);
            }
            @finally
            {
                free(post);
                post = NULL;
            }
        }
        if (postLine) [c.lines addObject:postLine];
        if (s->negSeenLive == SC38_TRI_YES) [c.lines addObject:@"    anh sau: CO client song cua mau am -> BAT THUONG (chi ghi co thay doi, khong suy nguyen nhan)"];
        if (role == SC38_ROLE_FRONT) [c.lines addObject:[NSString stringWithFormat:@"    phia truoc sau goi: %s", s->frontStill ? "van dung app nay hien thi, khong bi che" : "KHONG con xac nhan (doi app / bi che / canh tranh / thieu anh)"]];

        if (role != SC38_ROLE_NEG)
        {
            SC38PidState end = SC38PidOfApp(app, &pidEnd, c); // cuoi khoang quan sat
            s->pidStable = (before == SC38_PID_OK && after == SC38_PID_OK && end == SC38_PID_OK &&
                            pidBefore == pidAfter && pidAfter == pidEnd);
            s->f[0] = SC38CmpStr(ident.UTF8String, sIdent.UTF8String);
            s->f[1] = SC38CmpStr(bid.UTF8String, hBid.UTF8String);
            s->f[2] = SC38CmpStr(bid.UTF8String, cpBid.UTF8String);
            s->f[3] = SC38CmpPid(pidAfter, cpPid);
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
    [c.lines addObject:[NSString stringWithFormat:@"    => %s%s", SC38OutcomeName(SC38Classify(s)),
                        (SC38Classify(s) != SC38_S_LECH && SC38SampleLechEvidence(s)) ? " (dong thoi LECH xac thuc)" : ""]];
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
    long long expectPid[SC38_MAX_SAMPLES] = {0, 0, 0, 0}; // R4: PID da chot cho tung mau duong
    int nSamples = 0;
    SC38Plan plan;
    memset(&plan, 0, sizeof(plan));
    SC38RunInfo info;
    memset(&info, 0, sizeof(info));
    BOOL ran = NO, incomplete = NO;
    // NV-03A.1: anh truoc tren heap (chi gia tri), giai phong o @finally
    SC38Snap *pre = (SC38Snap *)calloc(1, sizeof(SC38Snap));
    if (pre) { SC38SnapBegin(pre, 0); pre->status = SC38_SNAP_NOTTAKEN; }
    // NV-03A.2: thong ke quy app (chi quan sat). Ham nay chi chay khi diagDryRun bat (SCSplitWindow) -> OFF khong doc/ghi gi them.
    SC38Attr *attr = (SC38Attr *)calloc(1, sizeof(SC38Attr));
    NSString *src1Bid = nil; // bundle nguon 1 da xac thuc (doi chieu sau, khong dung chon mau)
    @try
    {
        // vong 2 (kiem chung muc 4): khoi tao trong @try de @finally luon giai phong
        c.attrRecv = [NSMutableArray arrayWithObjects:[NSNull null], [NSNull null], [NSNull null], nil];
        c.attrAbsent = [NSMutableArray arrayWithObjects:[NSNull null], [NSNull null], [NSNull null], nil];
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
            // NV-03A.1 (1): anh scene doc lap TRUOC moi loi goi, co trang thai hien thi
            NSString *preType = nil, *preBad = nil;
            if (pre) SC38TakeSnap(manager, pre, YES, c, &preType, &preBad, attr);
            c.preSnap = pre;
            if (pre) [c.lines addObject:SC38SnapLine("anh truoc", pre, preType, preBad)];

            // NV-03A.1 (2): app phia truoc hai nguon chi doc
            // Nguon 1: getter cu, co trang thai doc (nil that tach khoi khong doc duoc)
            SC38Src1 s1 = SC38_SRC1_UNKNOWN;
            long long p1 = 0;
            NSString *b1 = nil;
            id app1 = nil;
            {
                int st = 0;
                id uiapp = [UIApplication sharedApplication];
                app1 = uiapp ? SC38Get(uiapp, @"_accessibilityFrontMostApplication", c, &st) : nil;
                if (uiapp && st && !app1) s1 = SC38_SRC1_NIL;
                else if (app1)
                {
                    b1 = SC38Str(SCGetObj(app1, @"bundleIdentifier", c));
                    if (b1 && SC38PidOfApp(app1, &p1, c) == SC38_PID_OK) s1 = SC38_SRC1_APP;
                }
            }
            if (s1 == SC38_SRC1_APP) src1Bid = b1; // NV-03A.2 muc 3.4
            // Nguon 2: scene ung dung hien thi, khong bi che, trong anh truoc tron ven
            int fgIdx = -1;
            SC38Fg2 s2 = pre ? SC38SnapForeground(pre, &fgIdx) : SC38_FG2_UNKNOWN;
            const char *b2 = fgIdx >= 0 ? pre->el[fgIdx].bundle : NULL;
            long long p2 = fgIdx >= 0 ? pre->el[fgIdx].pid : 0;
            SC38FrontMode fmode = SC38FrontDecide(s1, b1.UTF8String, p1, s2, b2, p2);
            id front = nil;
            NSString *frontBid = nil;
            long long frontPidVal = 0;
            if (fmode == SC38_FRONT_TWO) { front = app1; frontBid = b1; }
            else if (fmode == SC38_FRONT_ONE_TESTER)
            {
                frontBid = [NSString stringWithUTF8String:b2];
                front = SCSigOK(ctrl, @"applicationWithBundleIdentifier:", @"@@:@", c) ? objcInvoke_1(ctrl, @"applicationWithBundleIdentifier:", frontBid) : nil;
                // PID cua app (processState) phai trung PID cua scene hien thi
                if (!front || SC38PidOfApp(front, &frontPidVal, c) != SC38_PID_OK || SC38CmpPid(frontPidVal, p2) != SC38_CMP_MATCH)
                {
                    fmode = SC38_FRONT_CONFLICT;
                    front = nil;
                    frontBid = nil;
                }
            }
            SC38PidState frontPid = (front && SC38PidOfApp(front, &frontPidVal, c) == SC38_PID_OK) ? SC38_PID_OK : SC38_PID_UNKNOWN;
            SC38PlanInit(&plan, SC38FrontAccepted(fmode) ? frontBid.UTF8String : NULL, frontPid);
            [c.lines addObject:[NSString stringWithFormat:@"  app phia truoc: nguon 1 (getter) %s; nguon 2 (scene hien thi) %s => %s%@",
                                s1 == SC38_SRC1_APP ? "co app" : s1 == SC38_SRC1_NIL ? "nil that" : "KHONG RO",
                                s2 == SC38_FG2_UNIQUE ? "dung 1 app" : s2 == SC38_FG2_ZERO ? "0 app" : s2 == SC38_FG2_MULTI ? "NHIEU ung vien" : "KHONG RO",
                                SC38FrontModeName(fmode), plan.haveFront ? [NSString stringWithFormat:@"; app = %@", SCStr(frontBid)] : @""]];

            NSSet<NSString *> *running = SC38RunningBundles(ctrl, c);
            if (!running) [c.lines addObject:@"  nguon thu hai (runningApplications) KHONG RO / rong -> khong chon mau am"];
            if (plan.haveFront) SC38PlanNoteFront(&plan, !running ? SC38_TRI_UNKNOWN : ([running containsObject:frontBid] ? SC38_TRI_YES : SC38_TRI_NO));

            NSMutableArray *others = [NSMutableArray array];
            NSMutableArray<NSNumber *> *othersPid = [NSMutableArray array];
            id negApp = nil;
            for (id app in all)
            {
                if (SC38PlanShouldStop(&plan) || c.exhausted) break;
                NSString *b = SC38Str(SCGetObj(app, @"bundleIdentifier", c));
                SC38AppRec r;
                r.bundle = b.UTF8String;
                long long rpid0 = 0;
                r.pid = SC38PidOfApp(app, &rpid0, c);
                r.inRunningList = (!running || !b) ? SC38_TRI_UNKNOWN : ([running containsObject:b] ? SC38_TRI_YES : SC38_TRI_NO);
                r.isApple = [b hasPrefix:@"com.apple."] ? 1 : 0;
                r.snapScene = (pre && r.pid == SC38_PID_OK) ? SC38SnapHasApp(pre, r.bundle, rpid0) : SC38_TRI_UNKNOWN;
                r.snapLive = pre ? SC38SnapLive(pre, r.bundle) : SC38_TRI_UNKNOWN;
                SC38Pick pk = SC38PlanFeed(&plan, &r);
                if (pk == SC38_PICK_OTHER) { [others addObject:app]; [othersPid addObject:@(rpid0)]; }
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
            for (int i = 0; i < n; i++)
            {
                roles[i] = i < nFront ? SC38_ROLE_FRONT : i < nFront + nOther ? SC38_ROLE_OTHER : SC38_ROLE_NEG;
                // R4: PID ky vong - phia truoc theo scene hien thi da xac nhan; app khac theo PID luc chon (trung anh truoc)
                expectPid[i] = roles[i] == SC38_ROLE_FRONT ? p2 : roles[i] == SC38_ROLE_OTHER ? othersPid[i - nFront].longLongValue : 0;
            }
            c.roles = roles;
            c.expected = expectPid;
            c.negBid = (plan.haveNeg && negApp) ? [NSString stringWithUTF8String:plan.negBid] : nil;

            [c.lines addObject:[NSString stringWithFormat:@"  chon mau: duyet %d app%s; phia truoc=%d, khac=%d/%d, am=%d%s%s; bo: khong bundle %d, trung %d, tien trinh KHONG RO %d, am thieu nguon %d",
                                plan.scanned, plan.truncated ? " (CAT vi gioi han, chua du mau)" : "", nFront, nOther, SC38_MAX_OTHER, plan.haveNeg,
                                plan.listContradict ? "; danh sach chay MAU THUAN" : "", plan.negDropped ? " (da bo mau am)" : "",
                                plan.rejNoBundle, plan.rejDup, plan.rejPidUnknown, plan.negNoEvidence]];
            [c.lines addObject:[NSString stringWithFormat:@"  chon mau (NV-03A.1): bo app khac khong co scene trong anh truoc %d; bo ung vien am co client song trong anh truoc %d",
                                plan.rejNoScene, plan.rejNegLive]];

            // NV-03A.2: quan sat (muc 3.5, 3.6, 9.3, 9.4) - toi da 7 dong, KHONG anh huong quyet dinh goi
            if (pre && attr)
            {
                [c.lines addObject:[NSString stringWithFormat:@"  A.2 anh truoc: da xet %d/%d%s; LIVE %d (vao quyet dinh A.1 %d, bang chung %d), NIL %d, CHUA XAC MINH %d, KHONG DOC %d",
                                    pre->visited, pre->total, pre->scanAborted ? " (DUNG GIUA CHUNG)" : "", pre->nLive, pre->n, pre->nx,
                                    pre->nNil, pre->nUnverified, pre->nUnread]];
                static const char *stepNames[SC38_AS_N] = {"qua", "THIEU", "sai chu ky", "sai receiver", "nil", "sai ket qua", "ngoai le", "bo qua/ngan sach", "mau thuan/forward"};
                for (int k = 0; k < 3; k++)
                {
                    NSMutableString *cnt = [NSMutableString string];
                    for (int o = 0; o < SC38_AS_N; o++) if (attr->step[k][o]) [cnt appendFormat:@"%s%s %d", cnt.length ? ", " : "", stepNames[o], attr->step[k][o]];
                    id recv = c.attrRecv[k], absent = c.attrAbsent[k];
                    [c.lines addObject:[NSString stringWithFormat:@"  A.2 quy app buoc %d: %@; %@%@", k + 1,
                                        [recv isKindOfClass:[NSString class]] ? recv : @"khong quan sat duoc", cnt.length ? cnt : @"chua toi",
                                        [absent isKindOfClass:[NSString class]] ? [NSString stringWithFormat:@"; THIEU tren lop %@", absent] : @""]];
                }
                [c.lines addObject:[NSString stringWithFormat:@"  A.2 kiem cheo LIVE: khop %d, LECH %d, khong doc %d; NIL: quy duoc %d, khong quy %d",
                                    attr->liveMatch, attr->liveMismatch, attr->liveUnread, attr->nilAttr, attr->nilUnattr]];
                const char *fb = plan.haveFront ? plan.frontBid : NULL, *nb = c.negBid ? c.negBid.UTF8String : NULL, *sb = src1Bid.UTF8String;
                int g[SC38_AG_N] = {0};
                for (int i = 0; i < attr->nNilBid; i++) g[SC38AttrGroupOf(attr->nilBid[i], fb, sb, nb, (const char (*)[SC38_BID_MAX])plan.otherBid, plan.nOther)]++;
                static const char *gNames[SC38_AG_N] = {"trung front", "trung nguon 1", "trung mau am", "trung mau khac", "com.apple.*", "khac"};
                NSMutableString *gl = [NSMutableString string];
                for (int k = 0; k < SC38_AG_N; k++)
                {
                    if (SC38AttrGroupApplicable((SC38AttrGroup)k, fb, sb, nb, plan.nOther)) [gl appendFormat:@"%s%s %d", gl.length ? ", " : "", gNames[k], g[k]];
                    else [gl appendFormat:@"%s%s khong ap dung", gl.length ? ", " : "", gNames[k]];
                }
                [c.lines addObject:[NSString stringWithFormat:@"  A.2 nhom NIL da quy (moi NIL dung 1 nhom): %@", gl]];
                SC38AttrVerdict av = SC38AttrDecide(attr, pre);
                [c.lines addObject:[NSString stringWithFormat:@"  A.2 KET LUAN QUAN SAT: %s (chi de trinh; khong mo duong goi, khong nghiem thu SC-038)",
                                    av == SC38_AV_DUNG ? "DUNG HUONG QUY APP (co LIVE lech hoac xac nhan thieu getter)" :
                                    av == SC38_AV_DU ? "DU CAN CU TRINH CAN NHAC A.3" : "THIEU DU LIEU"]];
            }
            if (src1Bid) [c.lines addObject:[NSString stringWithFormat:@"  A.2 nguon 1 bundle (doi chieu sau, khong dung chon mau): %@", src1Bid]];

            if (!pre || !SC38SnapComplete(pre)) incomplete = YES; // anh truoc thieu -> chan DU ca khoi
            if (!SC38ShouldCall(pre, plan.haveFront, plan.haveNeg))
            {
                [c.lines addObject:[NSString stringWithFormat:@"  KHONG goi ung vien: chua co doi chung hop le [%s%s%s]",
                                    (!pre || !SC38SnapComplete(pre)) ? "anh truoc khong tron ven; " : "", plan.haveFront ? "" : "khong co app phia truoc duoc nhan; ",
                                    plan.haveNeg ? "" : "khong co mau am; "]];
            }
            else if (!c.exhausted && n > 0)
            {
                nSamples = n; // da dien san (bo chay memset truoc khi goi); mau chua toi duoc tinh KHONG RO
                SC38RunPlan(roles, expectPid, n, SC38Pre, SC38Measure, (__bridge void *)c, samples, &info);
                if (info.stopped)
                    [c.lines addObject:[NSString stringWithFormat:@"  DUNG sau mau %d vi %s; %d mau khong goi", info.stoppedAfter + 1,
                                        info.frontStop ? "mau phia truoc mat dieu kien / khong dat" : "BAT THUONG", info.notRun]];
                if (c.exhausted) incomplete = YES;
            }
        }
    }
    @catch (NSException *e)
    {
        incomplete = YES;
        [c.lines addObject:[NSString stringWithFormat:@"  LOI (khoi dang do): %@", e.name]];
    }
    @finally
    {
        c.preSnap = NULL;
        free(pre);
        pre = NULL;
        free(attr);
        attr = NULL;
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
                        info.calls, (long)c.ops, c.exhausted ? [NSString stringWithFormat:@" (HET NGAN SACH, tu choi %ld)", (long)c.rejected].UTF8String : ""]];
    [c.lines addObject:@"  Ghi chu: ket luan A.1 can 2 khoi DU voi 2 app phia truoc KHAC nhau tren 2 cua so KHAC nhau. Khong suy ra goi YES / duong host an toan."];

    if (c.skips.count)
        [c.lines addObject:[NSString stringWithFormat:@"  KHONG RO, khong goi: %@%@", [c.skips.array componentsJoinedByString:@"; "],
                            c.skipExtra ? [NSString stringWithFormat:@" (+%lu muc khac)", (unsigned long)c.skipExtra] : @""]];

    NSString *block = [NSString stringWithFormat:@"[SplitCar] SC-038 DO KHO (NV-03A.2) lan %d (chi doc, createPrimaryIfRequired:NO, khong mo khoa, khong yeu cau tao scene (y dinh, chua do); ket qua chi de tham khao):\n%@",
                       sRunNo, [c.lines componentsJoinedByString:@"\n"]];
    block = SCRedactString(block); // SC-038.3: loc TRUOC ca hai kenh
    NSLog(@"%@", block);
    SCFileLogWrite(block);
}

#endif // SC_SC038_CORE_ONLY
