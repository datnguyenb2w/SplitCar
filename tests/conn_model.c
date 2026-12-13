// Mo hinh kiem thu doc lap cho SC-039 (0.2.5-7.2).
// Goi TRUC TIEP src/SCConnLogic.c - cung logic ma tweak dung (khong viet lai).
// Phan duoc kiem: thu tu su kien, the he, tap man hinh da ngat, phan loai 3 trang thai, tong hop teardown.
// KHONG kiem duoc o day (can Objective-C/UIKit/thiet bi): iOS co phat su kien dung nhu kich ban khong,
// ABI cua API rieng, @try/@catch that, view/window that, don tung slot.
#include "../src/SCConnLogic.h"
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>

#define MAXS 8
#define MAXT 256
#define S(i) ((SCScreenRef)(intptr_t)(i))
#define ID(p) ((int)(intptr_t)(p))

typedef struct { double at; SCTimerKind kind; unsigned gen; int attempt; SCScreenRef pref; int live; } Timer;

typedef struct
{
    int listed[MAXS], dead[MAXS], suspect[MAXS]; SCTri car[MAXS];
    int phys[MAXS];         // 0.2.5-7.3: trang thai cam that, do KICH BAN quy dinh, doc lap voi dead (do ma tu danh dau)
    int attached;           // 0 = khong co cua so
    unsigned session;       // phien cua so hien tai (#n), 0 neu khong co
    unsigned sessionSeq;
    int shown;
    unsigned minimizedSessions; // bitmask phien da bi thu nho
    unsigned toredownSessions;  // bitmask phien da bi teardown
    double now;
    Timer timers[MAXT]; int ntimers;
    int phase;              // 1 = dang xu ly su kien/lich NGAT
    int created, teardowns, minimizes, violations;
    int isCarCalls[MAXS];
    int verbose;
} World;

static World W; static SCConn C; static SCConnWorld CW;
static int failures = 0, checks = 0;

static int wIsListed(void *x, SCScreenRef s) { (void)x; return s && W.listed[ID(s)]; }
static SCTri wIsCar(void *x, SCScreenRef s) { (void)x; if (!s) return SCTriUnknown; W.isCarCalls[ID(s)]++; return W.car[ID(s)]; }
static int wIsDead(void *x, SCScreenRef s) { (void)x; return s && W.dead[ID(s)]; }
static int wList(void *x, SCScreenRef *out, int max) { (void)x; int n = 0; for (int i = 1; i < MAXS && n < max; i++) if (W.listed[i]) out[n++] = S(i); return n; }
static SCScreenRef wAttached(void *x) { (void)x; return W.attached ? S(W.attached) : 0; }
static unsigned wSession(void *x) { (void)x; return W.attached ? W.session : 0; }
static int wShown(void *x) { (void)x; return W.attached && W.shown; }
static void wMark(void *x, SCScreenRef s) { (void)x; W.dead[ID(s)] = 1; }
static void wUnmark(void *x, SCScreenRef s) { (void)x; W.dead[ID(s)] = 0; }
static int wIsSusp(void *x, SCScreenRef s) { (void)x; return s && W.suspect[ID(s)]; }
static void wMarkSusp(void *x, SCScreenRef s) { (void)x; W.suspect[ID(s)] = 1; }
static void wUnmarkSusp(void *x, SCScreenRef s) { (void)x; W.suspect[ID(s)] = 0; }
static void wSchedule(void *x, SCTimerKind k, double d, unsigned g, int a, SCScreenRef p)
{ (void)x; if (W.ntimers >= MAXT) abort(); W.timers[W.ntimers++] = (Timer){ W.now + d, k, g, a, p, 1 }; }
static void wAttach(void *x, SCScreenRef s)
{
    (void)x; int i = ID(s);
    // Bat bien 1 (0.2.5-7.3): tieu chi DOC LAP voi trang thai noi bo - man hinh phai dang cam THAT (phys),
    // con trong danh sach va chac chan la xe. Khong doc W.dead (do chinh ma dang thu danh dau).
    if (!W.phys[i] || !W.listed[i] || W.car[i] != SCTriYes) { W.violations++; printf("    VI PHAM: tao cua so tren man hinh %d khong hop le\n", i); }
    // Bat bien 2: duong xu ly ngat khong bao gio tao cua so
    if (W.phase == 1) { W.violations++; printf("    VI PHAM: duong ngat tao cua so\n"); }
    W.attached = i; W.created++; W.session = ++W.sessionSeq; W.shown = 1;
}
static void wTeardown(void *x, const char *r, int md)
{ (void)x; (void)r; if (W.attached && md) W.dead[W.attached] = 1; if (W.attached) { W.teardowns++; W.toredownSessions |= 1u << W.session; } W.attached = 0; W.session = 0; }
static void wMinimize(void *x, const char *r) { (void)x; (void)r; W.minimizes++; if (W.attached) W.minimizedSessions |= 1u << W.session; }
static void wLog(void *x, const char *m) { (void)x; if (W.verbose) printf("      log: %s\n", m); }

static void reset(void)
{
    memset(&W, 0, sizeof W); memset(&C, 0, sizeof C);
    CW = (SCConnWorld){ 0, wIsListed, wIsCar, wIsDead, wList, wAttached, wSession, wShown, wMark, wUnmark, wIsSusp, wMarkSusp, wUnmarkSusp, wSchedule, wAttach, wTeardown, wMinimize, wLog };
    W.verbose = getenv("VERBOSE") != NULL;
}

// Chay moi lich den thoi diem t (theo thu tu thoi gian)
static void runUntil(double t)
{
    for (;;)
    {
        int best = -1;
        for (int i = 0; i < W.ntimers; i++)
            if (W.timers[i].live && W.timers[i].at <= t && (best < 0 || W.timers[i].at < W.timers[best].at)) best = i;
        if (best < 0) break;
        Timer tm = W.timers[best]; W.timers[best].live = 0; W.now = tm.at;
        W.phase = (tm.kind == SCTimerConnect) ? 0 : 1;
        SCConnOnTimer(&C, &CW, tm.kind, tm.gen, tm.attempt, tm.pref);
        W.phase = 0;
    }
    W.now = t;
}
// connectAt(s): man hinh s duoc cam that. disconnectAt(s): s bi rut that (con trong danh sach hay khong do kich ban quyet dinh)
static void connectAt(double t, int s) { runUntil(t); if (s) W.phys[s] = 1; W.phase = 0; SCConnOnConnect(&C, &CW, s ? S(s) : 0); }
static void disconnectAt(double t, int s) { runUntil(t); if (s) W.phys[s] = 0; W.phase = 1; SCConnOnDisconnect(&C, &CW, s ? S(s) : 0); W.phase = 0; }
static void plug(int s) { W.listed[s] = 1; W.car[s] = SCTriYes; W.phys[s] = 1; }
static int pendingTimers(SCTimerKind k) { int n = 0; for (int i = 0; i < W.ntimers; i++) if (W.timers[i].live && W.timers[i].kind == k) n++; return n; }

#define EXPECT(cond, msg) do { checks++; if (!(cond)) { failures++; printf("    SAI: %s\n", msg); } } while (0)
#define END_SCEN() EXPECT(W.violations == 0, "khong vi pham bat bien 1 va 2")

static void scen(const char *name) { reset(); printf("- %s\n", name); }

int main(void)
{
    // ---------------- Ket noi / ngat
    scen("K01 cam A -> co bong bong tren A");
    plug(1); connectAt(0, 1); runUntil(10);
    EXPECT(W.attached == 1 && W.created == 1, "cua so tren A"); END_SCEN();

    scen("K02 khoi dong khi dang cam A");
    plug(1); SCConnOnStartup(&C, &CW); runUntil(10);
    EXPECT(W.attached == 1, "cua so tren A"); END_SCEN();

    scen("K03 ngat dung A (A van con trong danh sach nhu T2c) -> teardown, khong dung lai");
    plug(1); connectAt(0, 1); disconnectAt(10, 1); runUntil(100);
    EXPECT(W.attached == 0 && W.teardowns == 1 && W.dead[1], "teardown, A danh dau da ngat");
    EXPECT(W.created == 1, "khong tao lai cua so"); END_SCEN();

    scen("K04 ngat A lap 2 lan + ngat nil sau do (A van trong danh sach)");
    plug(1); connectAt(0, 1); disconnectAt(10, 1); disconnectAt(10.2, 1); disconnectAt(11, 0); runUntil(200);
    EXPECT(W.attached == 0 && W.created == 1 && W.teardowns == 1, "chi teardown 1 lan, khong dung lai tu man hinh cu"); END_SCEN();

    scen("K05 ngat nil, A ra khoi danh sach sau 2 giay -> teardown");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(11.5); W.listed[1] = 0; runUntil(100);
    EXPECT(W.attached == 0 && W.teardowns == 1 && W.minimizes == 0, "teardown, khong thu nho"); END_SCEN();

    scen("K06 ngat nil, A con mai -> 3 lan kiem tra, thu nho, theo doi 60 giay, giu cua so");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(200);
    EXPECT(W.attached == 1 && W.minimizes == 1 && W.teardowns == 0, "chi thu nho, giu cua so"); END_SCEN();

    scen("K07 (Codex A) chua co cua so: Connect(B), 0,5s sau Disconnect(A) den muon -> B van co bong bong");
    plug(1); plug(2); connectAt(0, 2); disconnectAt(0.5, 1); W.listed[1] = 0; runUntil(10);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("K08 (0.2.5-7.4 fail-closed) Connect(B) roi Disconnect(nil): khong du bang chung -> KHONG bat buoc co bong bong");
    plug(2); connectAt(0, 2); disconnectAt(0.5, 0); runUntil(10);
    EXPECT(W.created == 0, "khong tao cua so khi bang chung mau thuan"); END_SCEN();

    scen("K08b sau ngat mo ho, Connect(B) RO RANG -> co bong bong tren B");
    plug(2); connectAt(0, 2); disconnectAt(0.5, 0); runUntil(5); connectAt(5, 2); runUntil(20);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("K09 (Codex A) A dang gan, Connect(B), Disconnect(A) -> cua so cuoi tren B, A da ngat");
    plug(1); connectAt(0, 1); runUntil(10); plug(2); connectAt(10, 2); disconnectAt(10.5, 1); runUntil(30);
    EXPECT(W.attached == 2 && W.dead[1], "cua so tren B, A danh dau ngat"); END_SCEN();

    scen("K10 Connect(B) -> Disconnect(B) truoc 3 giay -> khong dung B");
    plug(2); connectAt(0, 2); disconnectAt(1, 2); runUntil(20);
    EXPECT(W.attached == 0 && W.created == 0, "khong co cua so"); END_SCEN();

    scen("K11 A dang gan hop le, man hinh xe KHAC (C) bao ngat -> A giu nguyen, khong thu nho");
    plug(1); plug(3); connectAt(0, 1); runUntil(10); disconnectAt(10, 3); runUntil(200);
    EXPECT(W.attached == 1 && W.minimizes == 0 && W.teardowns == 0, "A giu nguyen"); END_SCEN();

    scen("K12 man hinh khong phai xe (AirPlay) bao ngat trong luc lich ket noi dang cho -> khong huy lich");
    plug(1); W.listed[4] = 1; W.car[4] = SCTriNo; connectAt(0, 1); disconnectAt(1, 4); runUntil(10);
    EXPECT(W.attached == 1 && W.minimizes == 0, "co cua so tren A, khong thu nho"); END_SCEN();

    scen("K13 iOS dung lai object A khi cam lai -> bo danh dau, co bong bong tren A");
    plug(1); connectAt(0, 1); disconnectAt(10, 1); runUntil(20); connectAt(20, 1); runUntil(30);
    EXPECT(W.attached == 1 && !W.dead[1] && W.created == 2, "cua so moi tren A"); END_SCEN();

    scen("K14 cam lai tao object moi B khi object cu A van trong danh sach -> cua so tren B, khong tren A");
    plug(1); connectAt(0, 1); disconnectAt(10, 1); runUntil(20); plug(2); connectAt(20, 2); runUntil(30);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("K15 (0.2.5-7.4) thong bao ket noi KHONG co object -> khong quet danh sach, khong tao cua so");
    plug(1); connectAt(0, 1); disconnectAt(10, 1); runUntil(20); plug(2); connectAt(20, 0); runUntil(30);
    EXPECT(W.created == 1 && W.attached == 0, "khong tao them cua so"); END_SCEN();

    scen("K16 (Codex C) ngat dung man hinh dang gan: khong truy van isCar len no truoc teardown");
    plug(1); connectAt(0, 1); runUntil(10); int before = W.isCarCalls[1]; W.car[1] = SCTriUnknown; disconnectAt(10, 1);
    EXPECT(W.isCarCalls[1] == before && W.teardowns == 1, "teardown ngay, khong goi isCar"); END_SCEN();

    scen("K17 (Codex C) doi tuong ngat KHONG RO (getter loi) khi co cua so -> di vao kiem tra, khong bo qua");
    plug(1); W.listed[5] = 1; W.car[5] = SCTriUnknown; connectAt(0, 1); runUntil(10); disconnectAt(10, 5); runUntil(11.2);
    EXPECT(pendingTimers(SCTimerDisconnect) == 1, "co lich kiem tra ngat"); runUntil(200);
    EXPECT(W.attached == 1 && W.minimizes == 1, "khong chac -> chi thu nho"); END_SCEN();

    scen("K18 thong bao ngat lap lai nhieu lan trong luc dang kiem tra -> chi mot chuoi kiem tra song");
    plug(1); connectAt(0, 1); runUntil(10); disconnectAt(10, 0); disconnectAt(10.5, 0); disconnectAt(12.5, 0); runUntil(200);
    EXPECT(W.minimizes == 1, "thu nho dung 1 lan"); END_SCEN();

    scen("K19 ket noi moi trong luc dang kiem tra ngat -> huy kiem tra ngat, khong thu nho");
    plug(1); connectAt(0, 1); runUntil(10); disconnectAt(10, 0); connectAt(11.5, 1); runUntil(200);
    EXPECT(W.attached == 1 && W.minimizes == 0, "giu cua so, khong thu nho"); END_SCEN();

    scen("K20 lich ket noi den luc man hinh uu tien da bi rut khoi danh sach va khong con xe nao");
    plug(1); connectAt(0, 1); W.listed[1] = 0; runUntil(10);
    EXPECT(W.attached == 0 && W.created == 0, "khong tao cua so"); END_SCEN();

    scen("K21 A dang gan, Connect(B), roi Disconnect(nil) den muon (0.2.5-7.4: tieu chi fail-closed)");
    plug(1); connectAt(0, 1); runUntil(10); plug(2); connectAt(10, 2); disconnectAt(10.5, 0); runUntil(200);
    // 0.2.5-7.4: ngat mo ho sau Connect(B) huy yeu cau B (fail-closed); A di theo chuoi kiem tra nhu cu
    EXPECT(W.created == 1 && W.attached == 1, "khong tao B khi bang chung mau thuan; giu A");
    EXPECT(W.minimizedSessions == (1u << 1), "chi phien A (#1) bi thu nho, khong phien nao khac"); END_SCEN();

    // ---------------- 0.2.5-7.3: cac chuoi Codex 03 dung bang mo hinh mo rong
    scen("K22 (Codex 03 3.3) Connect(B); Disconnect(B) luc getter B KHONG RO, chua co cua so; getter hoi phuc -> KHONG tao B");
    plug(2); connectAt(0, 2); runUntil(1); W.car[2] = SCTriUnknown; disconnectAt(1, 2); runUntil(2); W.car[2] = SCTriYes; runUntil(10);
    EXPECT(W.created == 0 && W.attached == 0, "khong co cua so tren B da rut"); END_SCEN();

    scen("K23 (Codex 03 3.4a) A dang gan; C bao ngat luc getter A tam KHONG RO roi hoi phuc -> A giu nguyen");
    plug(1); connectAt(0, 1); runUntil(10); plug(3); W.car[1] = SCTriUnknown; disconnectAt(10, 3); W.car[1] = SCTriYes; runUntil(100);
    EXPECT(W.attached == 1 && W.teardowns == 0 && W.minimizes == 0 && !W.dead[1], "A giu nguyen, khong thu nho"); END_SCEN();

    scen("K23b A dang gan; C bao ngat; getter A KHONG RO mai -> chi thu nho sau 3 lan, khong teardown");
    plug(1); connectAt(0, 1); runUntil(10); plug(3); W.car[1] = SCTriUnknown; disconnectAt(10, 3); runUntil(100);
    EXPECT(W.attached == 1 && W.teardowns == 0 && W.minimizes == 1, "thu nho, khong teardown"); END_SCEN();

    scen("K24 (Codex 03 3.4b) A dang gan; Connect(B); 0,5s sau Connect(X) khong phai xe -> chuyen sang B");
    plug(1); connectAt(0, 1); runUntil(10); plug(2); connectAt(10, 2); W.listed[4] = 1; W.car[4] = SCTriNo; connectAt(10.5, 4); runUntil(20);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("K25 (Codex 03 3.4c) A dang gan bi rut (van trong danh sach); Disconnect(nil); Connect(X) khong phai xe -> chuoi kiem tra A khong bi huy");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); W.listed[4] = 1; W.car[4] = SCTriNo; connectAt(10.5, 4); runUntil(100);
    EXPECT(W.minimizes == 1 && W.attached == 1, "chuoi kiem tra van chay toi thu nho"); END_SCEN();

    scen("K27 (Codex 03 3.4) A dang gan tam KHONG RO dung luc lich ket noi chay -> giu A, khong teardown");
    plug(1); connectAt(0, 1); runUntil(10); connectAt(10, 1); W.car[1] = SCTriUnknown; runUntil(20);
    EXPECT(W.attached == 1 && W.teardowns == 0, "giu A"); END_SCEN();

    scen("K28 (Codex 03 3.2) dung lai CUNG object A cho phien moi -> chuoi kiem tra cua phien cu khong tac dong phien moi");
    plug(1); plug(3); connectAt(0, 1); runUntil(10); W.shown = 0; connectAt(10, 1);
    W.car[1] = SCTriUnknown; disconnectAt(10.5, 3);           // chuoi kiem tra lai (phien #1)
    runUntil(12.9); W.car[1] = SCTriYes; runUntil(13.05);    // lich ket noi dung lai phien #2 tren A
    unsigned newSess = W.session; W.car[1] = SCTriUnknown; runUntil(200);
    EXPECT(W.attached == 1 && W.session == newSess && newSess == 2, "phien moi #2 tren A");
    EXPECT(!(W.minimizedSessions & (1u << newSess)) && !(W.toredownSessions & (1u << newSess)), "phien moi khong bi lich cu tac dong"); END_SCEN();

    scen("K29 (Codex 03 3.3) B bao ngat luc KHONG RO (khong co yeu cau dang cho); sau do quet du phong khong duoc chon lai B");
    plug(1); connectAt(0, 1); runUntil(10); plug(2); W.car[2] = SCTriUnknown; disconnectAt(10, 2); W.car[2] = SCTriYes;
    disconnectAt(11, 1); connectAt(12, 0); runUntil(30);
    EXPECT(W.attached == 0 && W.created == 1, "khong dung cua so tren B da rut"); END_SCEN();

    // ---------------- 0.2.5-7.4: sau ca cua Codex 04 (bat bien 1 theo phys phai dat o moi ca)
    scen("C1 K08 nhung B da rut that");
    plug(2); connectAt(0, 2); runUntil(0.5); W.phys[2] = 0; disconnectAt(0.5, 0); runUntil(10);
    EXPECT(W.created == 0, "khong tao"); END_SCEN();

    scen("C2 khoi dong khi cam A roi rut truoc giay 5 (thong bao nil)");
    plug(1); SCConnOnStartup(&C, &CW); runUntil(1); W.phys[1] = 0; disconnectAt(1, 0); runUntil(10);
    EXPECT(W.created == 0, "khong tao"); END_SCEN();

    scen("C3 T4: rut A (nil, A van trong danh sach), cam B nhung thong bao ket noi khong co object");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(15); plug(2); connectAt(15, 0); runUntil(100);
    EXPECT(W.created == 1 && W.attached != 1, "khong giu/tao cua so tren A da rut; tri hoan B duoc chap nhan"); END_SCEN();

    scen("C4 T4: rut A (nil), cam B xac nhan ro -> B");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(15); plug(2); connectAt(15, 2); runUntil(100);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("C5 T4: rut A (nil), cua so A dang an, cam lai bao nil -> khong dung lai A");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(15); W.shown = 0; plug(2); connectAt(15, 0); runUntil(100);
    EXPECT(W.created == 1, "khong dung lai cua so"); END_SCEN();

    scen("C6 T4: rut A (nil), Connect(B) luc B tam KHONG RO, B hoi phuc truoc khi lich chay -> B");
    plug(1); connectAt(0, 1); runUntil(10); W.phys[1] = 0; disconnectAt(10, 0); runUntil(15); plug(2); W.car[2] = SCTriUnknown; connectAt(15, 2); runUntil(16); W.car[2] = SCTriYes; runUntil(100);
    EXPECT(W.attached == 2, "cua so tren B"); END_SCEN();

    scen("C7 khoi dong, ngat mo ho, roi Connect(A) RO RANG -> co bong bong (hoi phuc)");
    plug(1); SCConnOnStartup(&C, &CW); runUntil(1); disconnectAt(1, 0); runUntil(10); connectAt(10, 1); runUntil(20);
    EXPECT(W.attached == 1, "cua so tren A"); END_SCEN();

    // ---------------- Tong hop teardown (SC-039 B, SC-026)
    printf("- T01 moi buoc thiet yeu da kiem tra -> HOAN TAT, duoc xoa co phien\n");
    { SCStep s[] = { {"picker",0,SCStepVerified}, {"slot trai",1,SCStepSkipped}, {"slot phai",1,SCStepSkipped}, {"an rootView",1,SCStepVerified}, {"khung 56",1,SCStepVerified}, {"bong bong",1,SCStepVerified} };
      SCOutcome o = SCSummarizeSteps(s, 6); EXPECT(o == SCOutcomeComplete && SCMayEndSession(1, o, 0), "HOAN TAT"); }
    printf("- T02 slot trai nem ngoai le (thiet yeu) -> CHUA HOAN TAT, giu co phien\n");
    { SCStep s[] = { {"slot trai",1,SCStepThrew}, {"slot phai",1,SCStepVerified}, {"an rootView",1,SCStepVerified} };
      SCOutcome o = SCSummarizeSteps(s, 3); EXPECT(o == SCOutcomeIncomplete && !SCMayEndSession(1, o, 0), "giu co"); }
    printf("- T03 buoc dua app ve nen chi 'da gui yeu cau' -> HOAN TAT (co yeu cau), duoc xoa co\n");
    { SCStep s[] = { {"slot trai",1,SCStepRequested}, {"an rootView",1,SCStepVerified} };
      SCOutcome o = SCSummarizeSteps(s, 2); EXPECT(o == SCOutcomeCompleteRequested && SCMayEndSession(1, o, 0), "hoan tat co yeu cau"); }
    printf("- T04 doi khung khong nem nhung kiem tra sau cho thay chua dung -> CHUA HOAN TAT\n");
    { SCStep s[] = { {"an rootView",1,SCStepVerified}, {"khung 56",1,SCStepUnverified} };
      SCOutcome o = SCSummarizeSteps(s, 2); EXPECT(o == SCOutcomeIncomplete && !SCMayEndSession(1, o, 0), "chua hoan tat"); }
    printf("- T05 buoc phu (picker) loi -> van duoc xoa co, bao canh bao\n");
    { SCStep s[] = { {"picker",0,SCStepThrew}, {"an rootView",1,SCStepVerified} };
      SCOutcome o = SCSummarizeSteps(s, 2); EXPECT(o == SCOutcomeCompleteRequested && SCMayEndSession(1, o, 0), "canh bao phu"); }
    printf("- T06 khong dang mo rong -> khong bao gio goi SCSessionEnded\n");
    { SCStep s[] = { {"an rootView",1,SCStepVerified} };
      EXPECT(!SCMayEndSession(0, SCSummarizeSteps(s, 1), 0), "khong xoa co"); }

    printf("- T07 (Codex 03 3.5) moi buoc dat nhung phien co LOI THIET YEU chua giai quyet tu truoc -> giu co phien\n");
    { SCStep s[] = { {"an rootView",1,SCStepVerified}, {"khung 56",1,SCStepVerified} };
      EXPECT(!SCMayEndSession(1, SCSummarizeSteps(s, 2), 1), "giu co vi loi truoc do"); }

    printf("\nKET QUA: %d/%d kiem tra dat\n", checks - failures, checks);
    return failures ? 1 : 0;
}
