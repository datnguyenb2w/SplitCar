// SplitCar - logic quyet dinh ket noi / ngat va tong hop ket qua teardown (C thuan, khong UIKit).
// 0.2.5-7.2: tweak (SpringBoard.xm, SCSplitWindow.mm) va mo hinh kiem thu (tests/conn_model.c)
// goi CHUNG cac ham nay. Phan nao can UIKit/thiet bi that thi nam o lop Objective-C (qua SCConnWorld).
#pragma once
#ifdef __cplusplus
extern "C" {
#endif

typedef const void *SCScreenRef;          // con tro UIScreen (hoac id gia trong mo hinh)

typedef enum { SCTriNo = 0, SCTriYes = 1, SCTriUnknown = 2 } SCTri;

typedef enum { SCTimerConnect = 0, SCTimerDisconnect = 1, SCTimerSlow = 2, SCTimerRecheck = 3 } SCTimerKind;

// "The gioi" ma bo dieu khien quan sat va tac dong. Tweak cai bang UIKit; mo hinh cai bang du lieu gia.
typedef struct SCConnWorld
{
    void *ctx;
    // Quan sat
    int (*isListed)(void *ctx, SCScreenRef s);                    // s co trong [UIScreen screens]
    SCTri (*isCar)(void *ctx, SCScreenRef s);                     // ba trang thai (SC-039 C)
    int (*isDead)(void *ctx, SCScreenRef s);                      // da danh dau ngat
    int (*listScreens)(void *ctx, SCScreenRef *out, int max);     // danh sach man hinh hien tai
    SCScreenRef (*attached)(void *ctx);                           // man hinh cua so dang gan (NULL neu khong co)
    unsigned (*attachedSession)(void *ctx);                       // 0.2.5-7.3: so phien cua so (#n), 0 neu khong co
    int (*attachedShown)(void *ctx);                              // 0.2.5-7.3: cua so dang gan co dang hien khong
    // Hanh dong
    void (*markDead)(void *ctx, SCScreenRef s);
    void (*unmarkDead)(void *ctx, SCScreenRef s);
    // 0.2.5-7.4 (fail-closed, Codex 04): man hinh BI NGHI NGO sau thong bao ngat mo ho
    int (*isSuspect)(void *ctx, SCScreenRef s);
    void (*markSuspect)(void *ctx, SCScreenRef s);
    void (*unmarkSuspect)(void *ctx, SCScreenRef s);
    void (*schedule)(void *ctx, SCTimerKind kind, double delay, unsigned gen, int attempt, SCScreenRef preferred);
    void (*attachWindow)(void *ctx, SCScreenRef s);               // tao cua so (bong bong thu gon) tren s
    void (*teardown)(void *ctx, const char *reason, int markDead);
    void (*minimize)(void *ctx, const char *reason);
    void (*log)(void *ctx, const char *msg);
} SCConnWorld;

typedef struct SCConn
{
    unsigned connectGen;      // SC-039 A: bo dem rieng cho lich ket noi
    unsigned disconnectGen;   // ... va rieng cho kiem tra ngat
    unsigned checkSession;    // 0.2.5-7.3 (Codex 03 3.2): chuoi kiem tra ngat gan voi phien cua so luc bat dau
    SCScreenRef pendingPref;  // 0.2.5-7.3 (Codex 03 3.3): man hinh cua yeu cau ket noi dang cho (chi so con tro)
    int pendingStartup;       // 0.2.5-7.4: yeu cau dang cho la cua lan khoi dong (duoc quet danh sach)
} SCConn;

// Su kien
void SCConnOnStartup(SCConn *c, const SCConnWorld *w);
void SCConnOnConnect(SCConn *c, const SCConnWorld *w, SCScreenRef obj);      // obj NULL neu note.object khong phai UIScreen
void SCConnOnDisconnect(SCConn *c, const SCConnWorld *w, SCScreenRef obj);
void SCConnOnTimer(SCConn *c, const SCConnWorld *w, SCTimerKind kind, unsigned gen, int attempt, SCScreenRef preferred);

// Man hinh xe hop le dau tien (trong danh sach, la xe chac chan, chua danh dau ngat, KHONG bi nghi ngo).
// 0.2.5-7.4: chi dung cho yeu cau cua lan khoi dong.
SCScreenRef SCConnFirstValidCar(const SCConnWorld *w);

// ---- Tong hop ket qua teardown / thu nho (SC-039 B, SC-026)
typedef enum
{
    SCStepVerified = 0,   // khong nem ngoai le VA trang thai sau buoc da duoc kiem tra la dung
    SCStepRequested = 1,  // khong nem ngoai le, da gui yeu cau, khong kiem tra duoc ket qua
    SCStepSkipped = 2,    // khong can lam (vd khong co slot)
    SCStepThrew = 3,      // nem ngoai le
    SCStepUnverified = 4, // khong nem ngoai le nhung kiem tra sau buoc cho thay CHUA dung
} SCStepStatus;

typedef struct { const char *name; int essential; SCStepStatus status; } SCStep;

typedef enum
{
    SCOutcomeComplete = 0,          // moi buoc thiet yeu Verified/Skipped, khong canh bao
    SCOutcomeCompleteRequested = 1, // thiet yeu deu dat nhung co buoc chi "da gui yeu cau" hoac buoc phu loi
    SCOutcomeIncomplete = 2,        // co buoc thiet yeu Threw/Unverified
} SCOutcome;

SCOutcome SCSummarizeSteps(const SCStep *steps, int n);
// SC-026: chi xoa co phien khi dang mo rong, khoi phuc KHONG o trang thai Incomplete,
// va KHONG con loi thiet yeu chua giai quyet tu truoc (0.2.5-7.3, Codex 03 3.5 / Bo)
int SCMayEndSession(int wasExpanded, SCOutcome o, int unresolvedEssentialFailure);
const char *SCOutcomeName(SCOutcome o);
const char *SCStepStatusName(SCStepStatus s);

#ifdef __cplusplus
}
#endif
