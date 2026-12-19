// NV-03A (0.2.5-10): kiem thu loi C thuan cua do kho SC-038 trong src/SCSupport.mm.
// Chay doc lap (workflow khong doi):
//   cc  -std=c11   -Wall -Wextra -Werror -o /tmp/sc038 tests/sc038_core_test.c && /tmp/sc038
//   c++ -std=c++17 -Wall -Wextra -Werror -x c++ -o /tmp/sc038pp tests/sc038_core_test.c && /tmp/sc038pp
// Bang dau vao/ket qua bam theo danh sach doi chung cua Codex (Issue #7, issuecomment-7736485180, muc 4).
#define SC_SC038_CORE_ONLY 1
#include "../src/SCSupport.mm"

#include <stdio.h>
#include <stdlib.h>

static int gFail = 0, gTotal = 0;
#define CHECK(cond, name) do { gTotal++; if (!(cond)) { gFail++; printf("FAIL %s (dong %d)\n", name, __LINE__); } } while (0)

static SC38AppRec rec(const char *b, SC38PidState pid, SC38Tri run, int apple)
{
    SC38AppRec r;
    r.bundle = b; r.pid = pid; r.inRunningList = run; r.isApple = apple;
    r.snapScene = SC38_TRI_YES; r.snapLive = SC38_TRI_NO; // mac dinh NV-03A.1: anh truoc xac nhan
    return r;
}

static SC38Sample pos(SC38Role role)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = role; s.called = 1;
    s.identityPresent = 1; s.identityTyped = 1; s.pidStable = 1; s.multi = SC38_MULTI_ONE; s.uniqueScene = SC38_CMP_MATCH;
    for (int i = 0; i < 4; i++) s.f[i] = SC38_CMP_MATCH;
    s.frontStill = 1; s.negSeenLive = SC38_TRI_NO; // NV-03A.1 R2/R3: anh sau xac nhan
    return s;
}

static SC38Sample neg(int present)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = SC38_ROLE_NEG; s.called = 1;
    s.identityPresent = present; s.identityTyped = present;
    s.negBefore = SC38_PID_NONE; s.negAfter = SC38_PID_NONE; s.negClient = SC38_CLIENT_NONE;
    s.negSeenLive = SC38_TRI_NO;
    return s;
}

static void test_pid_and_strings(void)
{
    CHECK(!SC38PidValid(0), "pid 0 khong hop le");
    CHECK(!SC38PidValid(-5), "pid am khong hop le");
    CHECK(!SC38PidValid((long long)INT_MAX + 1), "pid vuot INT_MAX");
    CHECK(SC38PidValid(1) && SC38PidValid(INT_MAX), "pid duong hop le");
    CHECK(SC38CmpPid(0, 0) == SC38_CMP_UNKNOWN, "hai PID 0 KHONG RO, khong KHOP");
    CHECK(SC38CmpPid(-1, -1) == SC38_CMP_UNKNOWN, "hai PID am KHONG RO");
    CHECK(SC38CmpPid(12, 12) == SC38_CMP_MATCH, "PID bang nhau KHOP");
    CHECK(SC38CmpPid(12, 13) == SC38_CMP_MISMATCH, "PID khac LECH");
    CHECK(SC38CmpPid(12, 0) == SC38_CMP_UNKNOWN, "mot PID thieu KHONG RO");
    CHECK(SC38CmpStr("", "") == SC38_CMP_UNKNOWN, "hai chuoi rong KHONG RO");
    CHECK(SC38CmpStr(NULL, NULL) == SC38_CMP_UNKNOWN, "hai nil KHONG RO");
    CHECK(SC38CmpStr("a", NULL) == SC38_CMP_UNKNOWN, "mot nil KHONG RO");
    CHECK(SC38CmpStr("com.a", "com.a") == SC38_CMP_MATCH, "chuoi bang KHOP");
    CHECK(SC38CmpStr("com.a", "com.b") == SC38_CMP_MISMATCH, "chuoi khac LECH");
    char longs[SC38_BID_MAX + 4];
    memset(longs, 'x', sizeof(longs) - 1); longs[sizeof(longs) - 1] = 0;
    CHECK(SC38CmpStr(longs, longs) == SC38_CMP_UNKNOWN, "chuoi qua dai KHONG RO");
}

static void test_plan(void)
{
    SC38Plan p;
    // khong co app phia truoc
    SC38PlanInit(&p, NULL, SC38_PID_OK);
    CHECK(!p.haveFront, "front nil -> khong co");
    SC38PlanInit(&p, "com.front", SC38_PID_UNKNOWN);
    CHECK(!p.haveFront, "front khong PID hop le -> khong nhan");
    SC38PlanInit(&p, "", SC38_PID_OK);
    CHECK(!p.haveFront, "front bundle rong -> khong nhan");
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    CHECK(p.haveFront && strcmp(p.frontBid, "com.front") == 0, "front hop le");

    // trung bundle voi front (khac con tro) bi loai
    char dupFront[] = "com.front";
    SC38AppRec r = rec(dupFront, SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejDup == 1, "trung bundle front khac con tro bi loai");

    // nil / sai kieu (bundle NULL) va PID KHONG RO
    r = rec(NULL, SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejNoBundle == 1, "bundle nil bi loai");
    r = rec("com.zero", SC38_PID_UNKNOWN, SC38_TRI_YES, 0); // vi du PID 0 -> UNKNOWN o lop ObjC
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejPidUnknown == 1, "PID KHONG RO khong thanh mau, khong thanh am");

    // app khac co tien trinh: toi da 2, trung bundle bi loai
    r = rec("com.o1", SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_OTHER, "o1 chon");
    char dupO1[] = "com.o1";
    r = rec(dupO1, SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejDup == 2, "o1 trung khac con tro bi loai");
    r = rec("com.o2", SC38_PID_OK, SC38_TRI_YES, 1);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_OTHER, "o2 chon (app Apple van duoc lam mau duong)");
    r = rec("com.o3", SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.nOther == 2, "khong qua 2 app khac");

    // mau am: can processState nil + nguon thu hai xac nhan + khong phai Apple
    r = rec("com.apple.x", SC38_PID_NONE, SC38_TRI_NO, 1);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && !p.haveNeg, "app Apple khong lam mau am");
    r = rec("com.n0", SC38_PID_NONE, SC38_TRI_UNKNOWN, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.negNoEvidence == 1, "thieu nguon doc lap -> khong chon am");
    r = rec("com.n1", SC38_PID_NONE, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.negNoEvidence == 2, "mau thuan giua hai nguon -> khong chon am");
    CHECK(!SC38PlanDone(&p), "chua du mau");
    r = rec("com.n2", SC38_PID_NONE, SC38_TRI_NO, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NEG && p.haveNeg, "am hop le duoc chon");
    CHECK(SC38PlanDone(&p) && SC38PlanShouldStop(&p) && !p.truncated, "du mau -> dung som, khong cat");
    int scanned = p.scanned;
    r = rec("com.more", SC38_PID_OK, SC38_TRI_YES, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.scanned == scanned, "sau khi du khong duyet them");

    // cat vi gioi han, chua du mau
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    for (int i = 0; i < SC38_SCAN_MAX + 10; i++)
    {
        if (SC38PlanShouldStop(&p)) break;
        r = rec("com.front", SC38_PID_OK, SC38_TRI_YES, 0); // toan trung -> khong bao gio du
        SC38PlanFeed(&p, &r);
    }
    CHECK(p.scanned == SC38_SCAN_MAX && p.truncated, "cham gioi han -> cat, danh dau truncated");
}

static void test_classify_and_verdict(void)
{
    SC38Sample s[4];
    unsigned fl = 0;

    // du mau, moi thu KHOP -> DU
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_OTHER); s[2] = pos(SC38_ROLE_OTHER); s[3] = neg(0);
    CHECK(SC38BlockVerdict(s, 4, 0, 0, &fl) == SC38_V_DU && fl == 0, "du mau -> DU");
    s[3] = neg(1);
    CHECK(SC38Classify(&s[3]) == SC38_N_OLD && SC38BlockVerdict(s, 4, 0, 0, &fl) == SC38_V_DU, "am co danh tinh (tuoi chua xac dinh) van tinh rieng, DU");
    CHECK(SC38BlockVerdict(s, 2, 0, 0, &fl) == SC38_V_MOHO && (fl & SC38F_NO_NEG), "thieu mau am -> MO HO");

    // khong co front
    SC38Sample nf[2] = { pos(SC38_ROLE_OTHER), neg(0) };
    CHECK(SC38BlockVerdict(nf, 2, 0, 0, &fl) == SC38_V_MOHO && (fl & SC38F_NO_FRONT), "khong front -> MO HO");

    // mau rong
    CHECK(SC38BlockVerdict(s, 0, 0, 0, &fl) == SC38_V_MOHO, "mau rong -> MO HO");

    // PID doi trong luc do
    SC38Sample a = pos(SC38_ROLE_FRONT); a.pidStable = 0;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "PID doi -> KHONG RO");
    a = pos(SC38_ROLE_FRONT); a.pidStable = 0; a.f[1] = SC38_CMP_MISMATCH;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "LECH tren mau khong on dinh khong tinh SAI");

    // hai scene cung PID
    a = pos(SC38_ROLE_FRONT); a.multi = SC38_MULTI_MANY;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "nhieu scene -> KHONG RO");
    s[0] = a; s[3] = neg(0);
    CHECK(SC38BlockVerdict(s, 4, 0, 0, &fl) == SC38_V_MOHO, "nhieu scene -> khoi MO HO");
    a = pos(SC38_ROLE_FRONT); a.multi = SC38_MULTI_UNKNOWN;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "so scene KHONG RO -> KHONG RO");

    // identity nil / sai kieu
    a = pos(SC38_ROLE_FRONT); a.identityPresent = 0; a.identityTyped = 0;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "identity nil tren mau duong -> KHONG RO");
    a = pos(SC38_ROLE_FRONT); a.identityTyped = 0;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "identity sai kieu -> KHONG RO");
    a = pos(SC38_ROLE_FRONT); a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "ngoai le -> KHONG RO");

    // mot LECH kem mot KHONG RO -> SAI
    s[0] = pos(SC38_ROLE_FRONT); s[0].f[2] = SC38_CMP_MISMATCH;
    s[1] = pos(SC38_ROLE_OTHER); s[1].f[3] = SC38_CMP_UNKNOWN;
    s[2] = pos(SC38_ROLE_OTHER); s[3] = neg(0);
    CHECK(SC38Classify(&s[1]) == SC38_S_UNCLEAR, "mot truong KHONG RO -> KHONG RO");
    CHECK(SC38BlockVerdict(s, 4, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_LECH) && (fl & SC38F_UNCLEAR), "LECH + KHONG RO -> SAI");
    // LECH tren mau 'khac' cung SAI du thieu mau am
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_OTHER); s[1].f[0] = SC38_CMP_MISMATCH;
    CHECK(SC38BlockVerdict(s, 2, 0, 0, &fl) == SC38_V_SAI, "LECH xac thuc -> SAI du mau khac thieu");

    // bat thuong o mau am: tien trinh xuat hien / scene song
    SC38Sample n = neg(0); n.negAfter = SC38_PID_OK;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "am: phat sinh tien trinh -> BAT THUONG");
    n = neg(1); n.negClient = SC38_CLIENT_LIVE;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "am: scene co client song -> BAT THUONG");
    s[0] = pos(SC38_ROLE_FRONT); s[1] = n;
    CHECK(SC38BlockVerdict(s, 2, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_ANOMALY), "bat thuong -> BAT THUONG, khong DU");
    n = neg(1); n.identityTyped = 0;
    CHECK(SC38Classify(&n) == SC38_N_UNCLEAR, "am sai kieu -> am KHONG RO");
    n = neg(0); n.threw = 1;
    CHECK(SC38Classify(&n) == SC38_N_UNCLEAR, "am ngoai le -> am KHONG RO");

    // cat vi gioi han: van danh dau; du mau thi khong lam MO HO, thieu mau thi MO HO
    s[0] = pos(SC38_ROLE_FRONT); s[1] = neg(0);
    CHECK(SC38BlockVerdict(s, 2, 1, 0, &fl) == SC38_V_DU && (fl & SC38F_TRUNC), "cat nhung du mau bat buoc -> DU, co ghi cat");
    CHECK(SC38BlockVerdict(s, 1, 1, 0, &fl) == SC38_V_MOHO && (fl & SC38F_TRUNC), "cat va thieu mau -> MO HO");

    // mau 'khac' KHONG RO du front va am deu dat -> MO HO (khong bo mau bat loi sau khi do)
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_OTHER); s[1].multi = SC38_MULTI_MANY; s[2] = neg(0);
    CHECK(SC38BlockVerdict(s, 3, 0, 0, &fl) == SC38_V_MOHO && (fl & SC38F_UNCLEAR), "mau khac KHONG RO -> MO HO");

    // LECH va BAT THUONG cung luc -> SAI (thu tu uu tien), van ghi co bat thuong
    s[0] = pos(SC38_ROLE_FRONT); s[0].f[0] = SC38_CMP_MISMATCH;
    s[1] = neg(0); s[1].negAfter = SC38_PID_OK;
    CHECK(SC38BlockVerdict(s, 2, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_ANOMALY), "LECH + BAT THUONG -> SAI, co co bat thuong");

    // hai front hoac hai am -> MO HO (khong ghep nham)
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_FRONT); s[2] = neg(0);
    CHECK(SC38BlockVerdict(s, 3, 0, 0, &fl) == SC38_V_MOHO, "hai front -> MO HO");

    CHECK(strcmp(SC38VerdictName(SC38_V_MOHO), "MO HO") == 0, "ten ket luan");
    CHECK(strcmp(SC38CmpName(SC38_CMP_UNKNOWN), "KHONG RO") == 0, "ten so sanh");
    CHECK(strcmp(SC38OutcomeName(SC38_S_OK), "KHOP DU") == 0, "ten ket qua");
}

// ---- Vong 2: hoi quy cho phan bien Codex R1-R5 (PR #8, review 6355265866)

static void test_r1_negative_states(void)
{
    SC38Sample x[3];
    unsigned fl = 0;
    // Doi chung cua Codex: client ton tai nhung pid khong doc duoc -> client KHONG RO (truoc day liveScene=0 -> DU)
    x[0] = pos(SC38_ROLE_FRONT); x[1] = neg(1); x[1].negClient = SC38_CLIENT_UNKNOWN;
    CHECK(SC38Classify(&x[1]) == SC38_N_UNCLEAR, "R1 client co, pid khong doc duoc -> am KHONG RO");
    CHECK(SC38BlockVerdict(x, 2, 0, 0, &fl) != SC38_V_DU, "R1 unknown client -> khong DU");
    // khong doc duoc handle/scene -> KHONG RO
    x[1] = neg(1); x[1].negClient = SC38_CLIENT_UNKNOWN;
    CHECK(SC38BlockVerdict(x, 2, 0, 0, &fl) == SC38_V_MOHO, "R1 thieu getter handle -> MO HO");
    // processState khong doc duoc sau goi -> KHONG RO, KHONG phai BAT THUONG
    x[1] = neg(0); x[1].negAfter = SC38_PID_UNKNOWN;
    CHECK(SC38Classify(&x[1]) == SC38_N_UNCLEAR, "R1 sau goi KHONG RO -> am KHONG RO, khong BAT THUONG");
    CHECK(SC38BlockVerdict(x, 2, 0, 0, &fl) == SC38_V_MOHO && !(fl & SC38F_ANOMALY), "R1 khong gop UNKNOWN vao bat thuong");
    // am that su nil, client da xac minh khong co -> hop le
    x[1] = neg(0);
    CHECK(SC38Classify(&x[1]) == SC38_N_NIL && SC38BlockVerdict(x, 2, 0, 0, &fl) == SC38_V_DU, "R1 am nil that su -> DU");
    // client co PID duong -> BAT THUONG
    x[1] = neg(1); x[1].negClient = SC38_CLIENT_LIVE;
    CHECK(SC38BlockVerdict(x, 2, 0, 0, &fl) == SC38_V_BATTHUONG, "R1 client PID duong -> BAT THUONG");
    // am chua goi -> KHONG RO
    x[1] = neg(0); x[1].called = 0;
    CHECK(SC38Classify(&x[1]) == SC38_N_UNCLEAR, "R1 am chua goi -> KHONG RO");

    // Danh sach chay mau thuan: app co PID nhung danh sach noi khong chay
    SC38Plan p;
    SC38AppRec r;
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    r = rec("com.n", SC38_PID_NONE, SC38_TRI_NO, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NEG, "R1 am duoc chon truoc khi thay mau thuan");
    r = rec("com.o", SC38_PID_OK, SC38_TRI_NO, 0);
    SC38PlanFeed(&p, &r);
    CHECK(p.listContradict, "R1 app co PID vang khoi danh sach -> mau thuan");
    SC38PlanFinish(&p);
    CHECK(!p.haveNeg && p.negDropped, "R1 mau thuan phat hien sau -> bo mau am");
    // mau thuan tu app phia truoc
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    SC38PlanNoteFront(&p, SC38_TRI_NO);
    r = rec("com.n", SC38_PID_NONE, SC38_TRI_NO, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && !p.haveNeg, "R1 front vang khoi danh sach -> khong chon am");
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    SC38PlanNoteFront(&p, SC38_TRI_YES);
    r = rec("com.n", SC38_PID_NONE, SC38_TRI_NO, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NEG, "R1 danh sach nhat quan -> chon am");
    SC38PlanFinish(&p);
    CHECK(p.haveNeg && !p.negDropped, "R1 nhat quan -> giu am");
}

// Bo chay gia lap: dem so lan goi ung vien
// pre gia lap tra (lop/bundle dung?, trang thai o lan doc cuoi, pid); meas gia lap ghi lai "truoc" nhan duoc,
// cham ung vien (called = 1) roi tra mau dinh san.
typedef struct
{
    int pre[4]; SC38PidState preState[4]; long long prePid[4]; int noTouch[4];
    SC38Sample res[4]; int calls; int preCalls; SC38PidState gotBefore[4]; long long gotPid[4];
} FakeRun;
static int fake_pre(void *ctx, int i, SC38PidState *st, long long *pid)
{
    FakeRun *f = (FakeRun *)ctx;
    f->preCalls++;
    *st = f->preState[i]; *pid = f->prePid[i];
    return f->pre[i];
}
static void fake_meas(void *ctx, int i, SC38PidState before, long long pidBefore, SC38Sample *out)
{
    FakeRun *f = (FakeRun *)ctx;
    f->calls++;
    f->gotBefore[i] = before; f->gotPid[i] = pidBefore;
    *out = f->res[i];
    out->called = f->noTouch[i] ? 0 : 1; // noTouch: meas tra ve ma khong cham ung vien
}
// Trang thai mac dinh hop vai tro: duong co PID 100+i, am khong co tien trinh
static void fake_defaults(FakeRun *f, const SC38Role *roles, int n)
{
    for (int i = 0; i < n; i++)
    {
        f->pre[i] = 1;
        f->preState[i] = roles[i] == SC38_ROLE_NEG ? SC38_PID_NONE : SC38_PID_OK;
        f->prePid[i] = roles[i] == SC38_ROLE_NEG ? 0 : 100 + i;
    }
}

static void test_r2_runner(void)
{
    SC38Sample out[4];
    SC38RunInfo info;
    unsigned fl = 0;
    FakeRun f;
    SC38Role roles[3] = { SC38_ROLE_FRONT, SC38_ROLE_NEG, SC38_ROLE_OTHER };

    // [front, am, khac]: am bat thuong sau goi -> khong goi mau khac
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK; f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && info.calls == 2, "R2 dung sau bat thuong: chi 2 lan goi");
    CHECK(info.stopped && info.stoppedAfter == 1 && info.notRun == 1 && out[2].notRun, "R2 mau sau danh dau khong chay");
    CHECK(SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_STOPPED), "R2 khoi BAT THUONG, co DA DUNG");

    // Mau am mat dieu kien truoc goi (da co PID) -> khong goi mau do
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.pre[1] = 0;
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && info.precheckFail == 1 && out[1].precheckFail && !out[1].called, "R2 am mat dieu kien -> khong goi");
    CHECK(SC38Classify(&out[1]) == SC38_N_UNCLEAR && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_MOHO, "R2 thieu bang chung -> MO HO");

    // SAI va BAT THUONG cung luc: ket luan SAI nhung van giu co dung.
    // (NV-03A.1 R4: front khong dat thi dung ngay, nen LECH dat o mau khac; thu tu [front, khac, am])
    SC38Role rolesFOA[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, rolesFOA, 3);
    f.res[0] = pos(SC38_ROLE_FRONT);
    f.res[1] = pos(SC38_ROLE_OTHER); f.res[1].f[1] = SC38_CMP_MISMATCH;
    f.res[2] = neg(0); f.res[2].negAfter = SC38_PID_OK;
    SC38RunPlan(rolesFOA, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 3 && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_STOPPED) && (fl & SC38F_ANOMALY), "R2 SAI van giu co dung");

    // Binh thuong: goi moi mau dung mot lan, pre duoc goi truoc moi lan
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0); f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 3 && f.preCalls == 3 && !info.stopped && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_DU, "R2 binh thuong -> 3 lan goi, DU");
    // bo chay ghi de vai tro theo ke hoach (mau gia lap tra sai vai tro khong lam lech)
    CHECK(out[1].role == SC38_ROLE_NEG && out[2].role == SC38_ROLE_OTHER, "R2 vai tro theo ke hoach");
}

static void test_r3_incomplete(void)
{
    SC38Sample x[3] = { pos(SC38_ROLE_FRONT), neg(1), pos(SC38_ROLE_OTHER) };
    unsigned fl = 0;
    // Doi chung cua Codex: da chon 3, mat mau thu ba do loi ngoai phep do -> khoi dang do
    CHECK(SC38BlockVerdict(x, 2, 0, 1, &fl) != SC38_V_DU && (fl & SC38F_INCOMPLETE), "R3 khoi dang do -> khong DU");
    // mau chua toi (bo chay da dien san, chua goi) -> KHONG RO
    SC38Sample y = pos(SC38_ROLE_OTHER); y.called = 0;
    x[2] = y;
    CHECK(SC38BlockVerdict(x, 3, 0, 0, &fl) == SC38_V_MOHO, "R3 mau chua goi -> MO HO");
    // giu LECH / BAT THUONG da thay du khoi dang do
    x[0].f[0] = SC38_CMP_MISMATCH;
    CHECK(SC38BlockVerdict(x, 2, 0, 1, &fl) == SC38_V_SAI, "R3 giu LECH khi dang do");
    x[0] = pos(SC38_ROLE_FRONT); x[1] = neg(0); x[1].negClient = SC38_CLIENT_LIVE;
    CHECK(SC38BlockVerdict(x, 2, 0, 1, &fl) == SC38_V_BATTHUONG, "R3 giu BAT THUONG khi dang do");
    // khong bat buoc app khac khi chi chon 2 mau hop le
    x[0] = pos(SC38_ROLE_FRONT); x[1] = neg(0);
    CHECK(SC38BlockVerdict(x, 2, 0, 0, &fl) == SC38_V_DU, "R3 2 mau hop le (khong co app khac) -> DU");
}

static void test_r5_scene_binding(void)
{
    SC38Sample a = pos(SC38_ROLE_FRONT);
    a.uniqueScene = SC38_CMP_MISMATCH; // allScenes chi co Y, handle tra X
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "R5 scene duy nhat khac scene cua handle -> KHONG RO");
    a.uniqueScene = SC38_CMP_UNKNOWN;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "R5 khong ghep duoc -> KHONG RO");
    a = pos(SC38_ROLE_FRONT); a.multi = SC38_MULTI_ZERO;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "R5 ZERO du 4 truong KHOP -> KHONG RO");
    // NUL nhung
    CHECK(SC38StrLenOKN("a\0x", 3) == 0, "R5 NUL nhung bi loai");
    CHECK(SC38StrLenOKN("abc", 3) == 3, "R5 chuoi thuong duoc nhan");
    CHECK(SC38StrLenOKN("abc", 4) == 0, "R5 do dai khai bao lech bi loai");
    CHECK(SC38StrLenOKN(NULL, 0) == 0, "R5 NULL bi loai");
}

// ---- Sua tap trung R2.1-R2.3 (PR #8, review 6359648608; quyet dinh issuecomment-7749216025)

static void test_r21_last_read_gates_call(void)
{
    SC38Sample out[4];
    SC38RunInfo info;
    unsigned fl = 0;
    FakeRun f;
    SC38Role roles[2] = { SC38_ROLE_FRONT, SC38_ROLE_NEG };

    // Lan doc cuoi cua mau am la KHONG RO (vd. het ngan sach o lan doc thu 3000) -> 0 lan goi cho mau am, MO HO
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.preState[1] = SC38_PID_UNKNOWN;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && info.calls == 1 && out[1].precheckFail && !out[1].called, "R2.1 am lan doc cuoi KHONG RO -> khong goi");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 am khong goi -> MO HO");

    // Lan doc cuoi cua mau am thay co tien trinh -> khong goi
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.preState[1] = SC38_PID_OK; f.prePid[1] = 77;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && out[1].precheckFail && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 am co tien trinh luc doc cuoi -> khong goi, MO HO");

    // Mau duong: lan doc cuoi khong co tien trinh / PID khong hop le -> khong goi
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.preState[0] = SC38_PID_NONE;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 0 && out[0].precheckFail && !out[0].called && out[1].notRun, "R2.1 front mat tien trinh luc doc cuoi -> khong goi, dung ca khoi (R4)");
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.prePid[0] = 0;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 0 && out[0].precheckFail && out[1].notRun, "R2.1 front PID 0 luc doc cuoi -> khong goi, dung ca khoi (R4)");

    // meas nhan dung ket qua cua lan doc cuoi lam du lieu "truoc" (khong doc lai)
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && f.gotBefore[0] == SC38_PID_OK && f.gotPid[0] == 100 && f.gotBefore[1] == SC38_PID_NONE, "R2.1 truoc = lan doc cuoi");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_DU, "R2.1 ca hop le giu nguyen DU");

    // Chi dem lan thuc su cham ung vien: meas tra ve ma khong cham -> khong tinh, mau KHONG RO
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.res[1].called = 1; f.noTouch[1] = 1;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(info.calls == 1 && !out[1].called && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 chi dem lan cham that");
    CHECK(!SC38PreAllows(SC38_ROLE_NEG, SC38_PID_UNKNOWN, 0, 0) && !SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, -1, -1) &&
          SC38PreAllows(SC38_ROLE_NEG, SC38_PID_NONE, 0, 0) && SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, 5, 5), "R2.1 dieu kien goi theo vai tro");

    // Doi chung Codex: mau am co du lieu "truoc" KHONG RO khong the ra DU (phong ve o lop phan loai)
    SC38Sample x[2] = { pos(SC38_ROLE_FRONT), neg(0) };
    x[1].negBefore = SC38_PID_UNKNOWN;
    CHECK(SC38BlockVerdict(x, 2, 0, 0, NULL) != SC38_V_DU, "R2.1 before UNKNOWN -> khong DU");
    x[1].negBefore = SC38_PID_OK;
    CHECK(SC38Classify(&x[1]) == SC38_N_UNCLEAR, "R2.1 before co tien trinh -> am KHONG RO");
}

static void test_r22_evidence_survives_exception(void)
{
    SC38Sample a;
    // Mau am: da doc duoc tien trinh sau goi, getter sau do nem -> van BAT THUONG
    a = neg(0); a.negAfter = SC38_PID_OK; a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_S_ANOMALY, "R2.2 am co PID sau goi + ngoai le -> BAT THUONG");
    a = neg(1); a.negClient = SC38_CLIENT_LIVE; a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_S_ANOMALY, "R2.2 am client song + ngoai le -> BAT THUONG");
    a = neg(1); a.negClient = SC38_CLIENT_UNKNOWN; a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_N_UNCLEAR, "R2.2 ngoai le khong co bang chung song -> KHONG RO");
    // Mau duong: LECH on dinh da xac lap, ngoai le luc ghi log -> van LECH
    a = pos(SC38_ROLE_FRONT); a.f[2] = SC38_CMP_MISMATCH; a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_S_LECH, "R2.2 LECH on dinh + ngoai le -> LECH");
    a = pos(SC38_ROLE_FRONT); a.threw = 1;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "R2.2 ngoai le khong LECH -> KHONG RO, khong DU");
    a = pos(SC38_ROLE_FRONT); a.f[2] = SC38_CMP_MISMATCH; a.threw = 1; a.pidStable = 0;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "R2.2 LECH chua on dinh + ngoai le -> KHONG RO");

    // Doi chung Codex qua bo chay: [front, am] am co PID sau goi roi nem
    SC38Sample out[2];
    SC38RunInfo info;
    unsigned fl = 0;
    FakeRun f;
    SC38Role roles[2] = { SC38_ROLE_FRONT, SC38_ROLE_NEG };
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK; f.res[1].threw = 1;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_ANOMALY) && info.stopped, "R2.2 giu PID quan sat duoc qua ngoai le");
}

static void test_r23_stop_flag_last(void)
{
    SC38Sample out[2];
    SC38RunInfo info;
    unsigned fl = 0;
    FakeRun f;
    SC38Role roles[2] = { SC38_ROLE_FRONT, SC38_ROLE_NEG };
    // [front, am bat thuong o cuoi]: khong con mau sau, van phai co co DA DUNG
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(info.stopped && info.notRun == 0 && out[1].stoppedHere, "R2.3 am cuoi bat thuong -> danh dau dung tai mau");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_STOPPED) && (fl & SC38F_ANOMALY), "R2.3 co DA DUNG khi am o cuoi");
    // kem SAI
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[0].f[0] = SC38_CMP_MISMATCH; f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK;
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_STOPPED), "R2.3 SAI + am cuoi bat thuong -> van co DA DUNG");
    // khong bat thuong -> khong co co dung
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(!info.stopped && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_DU && !(fl & SC38F_STOPPED), "R2.3 binh thuong -> khong co DA DUNG");
}

// ---- NV-03A.1 (Issue #9; dieu kien 7790617792, 7790681831, 7790949602)

static SC38Snap *snap_new(int total)
{
    SC38Snap *s = (SC38Snap *)calloc(1, sizeof(SC38Snap));
    SC38SnapBegin(s, total);
    return s;
}

static void test_a1_snapshot(void)
{
    SC38Snap *s = snap_new(3);
    CHECK(s->status == SC38_SNAP_OK && !SC38SnapComplete(s), "A1 anh chua du phan tu -> chua tron ven");
    CHECK(SC38SnapPut(s, 0, "com.a", 10, "sceneID:com.a-default", 1, SC38_TRI_YES, SC38_TRI_NO), "A1 them phan tu 1");
    CHECK(SC38SnapPut(s, 1, "com.b", 11, "sceneID:com.b-default", 1, SC38_TRI_NO, SC38_TRI_NO), "A1 them phan tu 2");
    CHECK(SC38SnapPut(s, 2, "com.sys", 12, "sceneID:sys", 0, SC38_TRI_NO, SC38_TRI_NO), "A1 them phan tu khong phai app");
    SC38SnapEnd(s);
    CHECK(SC38SnapComplete(s) && !s->fgIncomplete, "A1 anh tron ven");
    int idx = -1;
    CHECK(SC38SnapCount(s, "com.a", &idx) == 1 && idx == 0 && SC38SnapCount(s, "com.x", NULL) == 0, "A1 dem theo bundle");
    CHECK(SC38SnapHasApp(s, "com.a", 10) == SC38_TRI_YES && SC38SnapHasApp(s, "com.a", 99) == SC38_TRI_NO, "A1 HasApp can trung PID");
    CHECK(SC38SnapLive(s, "com.b") == SC38_TRI_YES && SC38SnapLive(s, "com.n") == SC38_TRI_NO, "A1 Live");
    free(s);

    // phan tu thu hai loi -> dung, giu ly do dau tien, khong tron ven, cac truy van KHONG RO
    s = snap_new(3);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    CHECK(!SC38SnapPut(s, 1, "com.b", 0, "id-b", 1, SC38_TRI_YES, SC38_TRI_NO), "A1 PID 0 -> loi phan tu");
    CHECK(s->status == SC38_SNAP_ELEM && s->firstBad == SC38_EL_BADPID && s->firstBadIndex == 1 && s->checked == 1, "A1 ghi ly do dau tien + so da kiem");
    CHECK(!SC38SnapPut(s, 2, "com.c", 12, "id-c", 1, SC38_TRI_YES, SC38_TRI_NO), "A1 sau loi khong them nua");
    SC38SnapEnd(s);
    CHECK(!SC38SnapComplete(s) && SC38SnapHasApp(s, "com.a", 10) == SC38_TRI_UNKNOWN && SC38SnapLive(s, "com.a") == SC38_TRI_UNKNOWN, "A1 anh thieu -> KHONG RO");
    free(s);

    // cac loai loi phan tu khac
    s = snap_new(1);
    SC38SnapPut(s, 0, "", 10, "id", 1, SC38_TRI_YES, SC38_TRI_NO);
    CHECK(s->firstBad == SC38_EL_BADBUNDLE, "A1 bundle rong");
    free(s);
    s = snap_new(1);
    SC38SnapPut(s, 0, "com.a", 10, NULL, 1, SC38_TRI_YES, SC38_TRI_NO);
    CHECK(s->firstBad == SC38_EL_BADIDENT, "A1 identifier nil");
    free(s);
    s = snap_new(2);
    SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_NILCLIENT, 0);
    SC38SnapFail(s, SC38_SNAP_BUDGET, SC38_EL_NONE, 1);
    CHECK(s->status == SC38_SNAP_ELEM && s->firstBad == SC38_EL_NILCLIENT && s->firstBadIndex == 0, "A1 client nil, giu ly do dau");
    free(s);
    // het ngan sach giua anh
    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapFail(s, SC38_SNAP_BUDGET, SC38_EL_NONE, 1);
    SC38SnapEnd(s);
    CHECK(s->status == SC38_SNAP_BUDGET && !SC38SnapComplete(s), "A1 het ngan sach giua anh -> khong tron ven");
    free(s);
    // tap doi trong luc duyet (so phan tu thuc it hon bao cao)
    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(!SC38SnapComplete(s) && s->status == SC38_SNAP_ELEM, "A1 thieu phan tu so voi bao cao -> khong tron ven");
    free(s);

    // moc 200 / 201
    s = snap_new(SC38_SNAP_MAX);
    char b[32];
    int okAll = 1;
    for (int i = 0; i < SC38_SNAP_MAX; i++) { snprintf(b, sizeof(b), "com.app%d", i); okAll &= SC38SnapPut(s, i, b, 100 + i, b, 0, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN); }
    SC38SnapEnd(s);
    CHECK(okAll && SC38SnapComplete(s), "A1 200 phan tu -> tron ven");
    free(s);
    s = snap_new(SC38_SNAP_MAX + 1);
    CHECK(s->status == SC38_SNAP_TOOMANY && !SC38SnapComplete(s), "A1 201 phan tu -> vuot tran");
    free(s);

    // tap rong tron ven
    s = snap_new(0);
    SC38SnapEnd(s);
    CHECK(SC38SnapComplete(s) && SC38SnapLive(s, "com.a") == SC38_TRI_NO, "A1 tap rong tron ven, 0 scene");
    free(s);
}

static void test_a1_foreground(void)
{
    SC38Snap *s = snap_new(3);
    int idx = -1;
    SC38SnapPut(s, 0, "com.music", 10, "id-m", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.bg", 11, "id-b", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapPut(s, 2, "com.sys", 12, "id-s", 0, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, &idx) == SC38_FG2_UNIQUE && idx == 0, "A1 nguon 2: dung 1 app hien thi");
    free(s);
    s = snap_new(2);
    SC38SnapPut(s, 0, "com.music", 10, "id-m", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.sysui", 12, "id-s", 0, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, &idx) == SC38_FG2_UNIQUE && idx == 0, "A1 phan tu khong phai app hien thi khong canh tranh");
    free(s);

    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.b", 11, "id-b", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, &idx) == SC38_FG2_MULTI && idx == -1, "A1 hai app cung hien thi -> NHIEU");
    free(s);

    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.a", 20, "id-a2", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_MULTI, "A1 cung bundle khac PID cung hien thi -> NHIEU");
    free(s);

    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.a", 10, "id-a2", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNIQUE, "A1 cung app hai scene hien thi -> van 1 app");
    free(s);

    s = snap_new(1);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_YES);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_ZERO, "A1 bi che -> khong tinh; 0 app");
    free(s);

    s = snap_new(1);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_UNKNOWN, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(s->fgIncomplete && SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "A1 thieu trang thai hien thi -> KHONG RO");
    free(s);

    s = snap_new(2);
    SC38SnapPut(s, 0, "com.a", 10, "id-a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "A1 anh khong tron ven -> nguon 2 KHONG RO");
    free(s);

    // Quyet dinh app phia truoc
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_UNIQUE, "com.a", 10) == SC38_FRONT_TWO, "A1 hai nguon khop");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_UNIQUE, "com.b", 11) == SC38_FRONT_CONFLICT, "A1 hai nguon khac app -> mau thuan");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_UNIQUE, "com.a", 12) == SC38_FRONT_CONFLICT, "A1 cung app khac PID -> mau thuan");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_ZERO, NULL, 0) == SC38_FRONT_CONFLICT, "A1 nguon 1 co app, nguon 2 = 0 -> mau thuan");
    CHECK(SC38FrontDecide(SC38_SRC1_NIL, NULL, 0, SC38_FG2_UNIQUE, "com.yt", 30) == SC38_FRONT_ONE_TESTER, "A1 ngoai le mot chieu: nil that + 1 app");
    CHECK(SC38FrontDecide(SC38_SRC1_NIL, NULL, 0, SC38_FG2_ZERO, NULL, 0) == SC38_FRONT_NONE, "A1 nil that + 0 app -> khong co");
    CHECK(SC38FrontDecide(SC38_SRC1_UNKNOWN, NULL, 0, SC38_FG2_UNIQUE, "com.yt", 30) == SC38_FRONT_UNKNOWN, "A1 nguon 1 KHONG RO (receiver nil/loi) -> khong thay the");
    CHECK(SC38FrontDecide(SC38_SRC1_NIL, NULL, 0, SC38_FG2_MULTI, NULL, 0) == SC38_FRONT_UNKNOWN, "A1 nhieu ung vien -> KHONG RO");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_UNKNOWN, NULL, 0) == SC38_FRONT_UNKNOWN, "A1 nguon 2 KHONG RO -> khong nhan");
    CHECK(SC38FrontDecide(SC38_SRC1_NIL, NULL, 0, SC38_FG2_UNIQUE, "com.yt", 0) == SC38_FRONT_UNKNOWN, "A1 nguon 2 PID khong hop le");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 0, SC38_FG2_UNIQUE, "com.a", 0) == SC38_FRONT_UNKNOWN, "A1 nguon 1 PID khong hop le");
    CHECK(SC38FrontDecide(SC38_SRC1_NIL, NULL, 0, SC38_FG2_MULTI, "com.a", 10) == SC38_FRONT_UNKNOWN, "A1 NHIEU khong duoc thay the du co bundle");
    CHECK(SC38FrontDecide(SC38_SRC1_APP, "com.a", 10, SC38_FG2_MULTI, "com.a", 10) == SC38_FRONT_UNKNOWN, "A1 NHIEU voi nguon 1 co app -> KHONG RO");
    CHECK(SC38FrontAccepted(SC38_FRONT_TWO) && SC38FrontAccepted(SC38_FRONT_ONE_TESTER) && !SC38FrontAccepted(SC38_FRONT_CONFLICT) &&
          !SC38FrontAccepted(SC38_FRONT_NONE) && !SC38FrontAccepted(SC38_FRONT_UNKNOWN), "A1 chi nhan hai che do");
}

static void test_a1_binding_and_gate(void)
{
    SC38Snap *pre = snap_new(2), *post = snap_new(2);
    SC38Multi m;
    SC38SnapPut(pre, 0, "com.a", 10, "sceneID:a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(pre, 1, "com.b", 11, "sceneID:b", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapEnd(pre);
    SC38SnapPut(post, 0, "com.a", 10, "sceneID:a", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapPut(post, 1, "com.b", 11, "sceneID:b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_MATCH && m == SC38_MULTI_ONE, "A1 ghep truoc/sau/handle khop");
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:x", &m) == SC38_CMP_UNKNOWN, "A1 identifier handle khac -> khong ghep");
    CHECK(SC38SceneBind(pre, post, "com.a", 99, "sceneID:a", &m) == SC38_CMP_UNKNOWN, "A1 PID app khac -> khong ghep");
    free(post);

    // cung doi tuong nhung identifier doi sau goi (doc moi phai phat hien)
    post = snap_new(2);
    SC38SnapPut(post, 0, "com.a", 10, "sceneID:a-new", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapPut(post, 1, "com.b", 11, "sceneID:b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a-new", &m) == SC38_CMP_UNKNOWN, "A1 identifier doi truoc/sau -> khong ghep");
    free(post);
    // PID client doi sau goi
    post = snap_new(2);
    SC38SnapPut(post, 0, "com.a", 77, "sceneID:a", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapPut(post, 1, "com.b", 11, "sceneID:b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN, "A1 PID client doi -> khong ghep");
    free(post);
    // them scene cung bundle khac PID sau goi -> NHIEU
    post = snap_new(3);
    SC38SnapPut(post, 0, "com.a", 10, "sceneID:a", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapPut(post, 1, "com.a", 55, "sceneID:a2", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapPut(post, 2, "com.b", 11, "sceneID:b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN && m == SC38_MULTI_MANY, "A1 cung bundle nhieu scene -> NHIEU");
    free(post);
    // mat scene sau goi
    post = snap_new(1);
    SC38SnapPut(post, 0, "com.b", 11, "sceneID:b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN && m == SC38_MULTI_ZERO, "A1 mat scene -> ZERO");
    free(post);
    // anh sau loi getter
    post = snap_new(2);
    SC38SnapFail(post, SC38_SNAP_ELEM, SC38_EL_UNREAD, 0);
    CHECK(SC38SceneBind(pre, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN && m == SC38_MULTI_UNKNOWN, "A1 anh sau loi -> KHONG RO");
    free(post);
    // anh truoc thieu, anh sau du
    SC38Snap *pre2 = snap_new(2);
    SC38SnapPut(pre2, 0, "com.a", 10, "sceneID:a", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(pre2);
    post = snap_new(1);
    SC38SnapPut(post, 0, "com.a", 10, "sceneID:a", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
    SC38SnapEnd(post);
    CHECK(SC38SceneBind(pre2, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN, "A1 anh truoc thieu -> khong ghep");

    // anh truoc da co hai scene cung bundle -> khong chung nhan duy nhat
    SC38Snap *pre3 = snap_new(2);
    SC38SnapPut(pre3, 0, "com.a", 10, "sceneID:a0", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPut(pre3, 1, "com.a", 10, "sceneID:a", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapEnd(pre3);
    CHECK(SC38SceneBind(pre3, post, "com.a", 10, "sceneID:a", &m) == SC38_CMP_UNKNOWN, "A1 anh truoc nhieu scene cung bundle -> khong ghep");
    free(pre3);

    // Cong goi: anh truoc thieu chan goi va chan DU ca khoi du front + am khop
    CHECK(!SC38ShouldCall(pre2, 1, 1), "A1 anh truoc thieu -> khong goi ung vien");
    CHECK(!SC38ShouldCall(pre, 0, 1) && !SC38ShouldCall(pre, 1, 0) && SC38ShouldCall(pre, 1, 1), "A1 can front + am + anh tron ven");
    SC38Sample x[2] = { pos(SC38_ROLE_FRONT), neg(0) };
    unsigned fl = 0;
    CHECK(SC38BlockVerdict(x, 2, 0, !SC38SnapComplete(pre2), &fl) == SC38_V_MOHO && (fl & SC38F_INCOMPLETE), "A1 anh truoc thieu -> MO HO du front+am khop");
    CHECK(SC38BlockVerdict(x, 2, 0, !SC38SnapComplete(pre), &fl) == SC38_V_DU, "A1 anh tron ven, 0 app khac -> co the DU");
    x[0].f[1] = SC38_CMP_MISMATCH;
    CHECK(SC38BlockVerdict(x, 2, 0, 1, &fl) == SC38_V_SAI, "A1 khoi dang do van giu LECH");
    free(post); free(pre2); free(pre);
}

static void test_a1_plan(void)
{
    SC38Plan p;
    SC38AppRec r;
    SC38PlanInit(&p, "com.front", SC38_PID_OK);
    // app khac khong co scene trong anh truoc -> khong chon (khong dung ten dich vu)
    r = rec("com.svc", SC38_PID_OK, SC38_TRI_YES, 1); r.snapScene = SC38_TRI_NO;
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejNoScene == 1, "A1 khac khong scene -> bo");
    r = rec("com.svc2", SC38_PID_OK, SC38_TRI_YES, 0); r.snapScene = SC38_TRI_UNKNOWN;
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejNoScene == 2, "A1 anh KHONG RO -> khong chon khac");
    r = rec("com.app", SC38_PID_OK, SC38_TRI_YES, 1);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_OTHER, "A1 khac co scene (ke ca Apple) -> chon");
    // am co client song trong anh truoc -> khong nhan, ung vien am sau van chon duoc (truoc khi chot)
    r = rec("com.n1", SC38_PID_NONE, SC38_TRI_NO, 0); r.snapLive = SC38_TRI_YES;
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NONE && p.rejNegLive == 1 && !p.haveNeg, "A1 am co client song -> bo");
    r = rec("com.n2", SC38_PID_NONE, SC38_TRI_NO, 0);
    CHECK(SC38PlanFeed(&p, &r) == SC38_PICK_NEG, "A1 am hop le ke tiep -> chon");
}

// ---- NV-03A.1 vong 1 (PR #10, review 6383333616): R1-R4

static void test_v1_r1_display_role(void)
{
    SC38Snap *s;
    int idx;
    // man hinh khac (khong phai man hinh chinh) dang hien thi -> loai tru ro, app tren man hinh chinh van duy nhat
    s = snap_new(2);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPutEx(s, 1, "com.b", 11, "id-b", SC38_TRI_YES, SC38_TRI_NO, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, &idx) == SC38_FG2_UNIQUE && idx == 0, "V1-R1 sai man hinh bi loai");
    free(s);
    // chi co app tren man hinh khac -> 0 app tren man hinh chinh
    s = snap_new(1);
    SC38SnapPutEx(s, 0, "com.b", 11, "id-b", SC38_TRI_YES, SC38_TRI_NO, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_ZERO, "V1-R1 app chi o man hinh khac -> 0");
    free(s);
    // sai vai tro -> loai
    s = snap_new(1);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_ZERO, "V1-R1 sai vai tro bi loai");
    free(s);
    // man hinh KHONG RO cua phan tu dang hien thi -> KHONG RO
    s = snap_new(1);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_UNKNOWN, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "V1-R1 man hinh KHONG RO -> KHONG RO");
    free(s);
    // vai tro KHONG RO -> KHONG RO
    s = snap_new(1);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_UNKNOWN, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "V1-R1 vai tro KHONG RO -> KHONG RO");
    free(s);
    // client chua phan loai (lop KHONG RO) dang hien thi canh tranh voi app hop le -> KHONG RO, khong coi la 'khong phai app'
    s = snap_new(2);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPutEx(s, 1, "com.x", 11, "id-x", SC38_TRI_UNKNOWN, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "V1-R1 client chua phan loai canh tranh -> KHONG RO");
    free(s);
    // client da biet KHONG phai app (lop khac) dang hien thi tren man hinh chinh, du settings co vai tro -> loai
    s = snap_new(2);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPutEx(s, 1, "com.svc", 12, "id-s", SC38_TRI_NO, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, &idx) == SC38_FG2_UNIQUE && idx == 0, "V1-R1 client khong phai app bi loai");
    free(s);
    // phan tu khong hien thi thi khong can phan loai man hinh/vai tro
    s = snap_new(2);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPutEx(s, 1, "com.x", 11, "id-x", SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNIQUE, "V1-R1 phan tu an khong can phan loai");
    free(s);
    // phan tu bat ky thieu trang thai hien thi -> KHONG RO (khong rieng app)
    s = snap_new(2);
    SC38SnapPutEx(s, 0, "com.a", 10, "id-a", SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapPutEx(s, 1, "com.x", 11, "id-x", SC38_TRI_NO, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapForeground(s, NULL) == SC38_FG2_UNKNOWN, "V1-R1 phan tu khong phai app thieu trang thai hien thi -> KHONG RO");
    free(s);
}

static void test_v1_r2_front_still(void)
{
    // Doi chung ca 1 cua Codex: anh sau A bi che, B len truoc -> front khong con xac nhan -> khong DU
    SC38Snap *a = snap_new(1), *b = snap_new(2);
    SC38SnapPut(a, 0, "com.a", 10, "id", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(a);
    SC38SnapPut(b, 0, "com.a", 10, "id", 1, SC38_TRI_NO, SC38_TRI_YES);
    SC38SnapPut(b, 1, "com.b", 11, "id2", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(b);
    SC38Sample x[2] = { pos(SC38_ROLE_FRONT), neg(0) };
    x[0].uniqueScene = SC38SceneBind(a, b, "com.a", 10, "id", &x[0].multi);
    x[0].frontStill = SC38FrontStill(b, "com.a", 10);
    unsigned fl = 0;
    CHECK(x[0].uniqueScene == SC38_CMP_MATCH && !x[0].frontStill, "V1-R2 ghep van khop nhung front khong con");
    CHECK(SC38Classify(&x[0]) == SC38_S_UNCLEAR && SC38BlockVerdict(x, 2, 0, 0, &fl) != SC38_V_DU, "V1-R2 doi chung ca 1: khong DU");
    // front van hien thi, cung PID -> con
    CHECK(SC38FrontStill(a, "com.a", 10) && !SC38FrontStill(a, "com.a", 11) && !SC38FrontStill(a, "com.b", 10), "V1-R2 front con: dung app va PID");
    // anh sau thieu -> khong con
    SC38Snap *c = snap_new(2);
    SC38SnapPut(c, 0, "com.a", 10, "id", 1, SC38_TRI_YES, SC38_TRI_NO);
    SC38SnapEnd(c);
    CHECK(!SC38FrontStill(c, "com.a", 10), "V1-R2 anh sau thieu -> khong con");
    // LECH tren front van giu (SAI), khong bi frontStill che
    x[0] = pos(SC38_ROLE_FRONT); x[0].f[2] = SC38_CMP_MISMATCH; x[0].frontStill = 0;
    CHECK(SC38Classify(&x[0]) == SC38_S_LECH, "V1-R2 LECH van uu tien");
    // mau khac khong can hien thi
    SC38Sample o = pos(SC38_ROLE_OTHER); o.frontStill = 0;
    CHECK(SC38Classify(&o) == SC38_S_OK, "V1-R2 mau khac khong buoc hien thi");
    free(a); free(b); free(c);
}

static void test_v1_r3_neg_post(void)
{
    SC38Sample n;
    // anh sau sach -> am hop le
    n = neg(0);
    CHECK(SC38Classify(&n) == SC38_N_NIL, "V1-R3 anh sau sach -> am hop le");
    // PID NONE, identity nil nhung anh sau co client song cua bundle am -> BAT THUONG
    n = neg(0); n.negSeenLive = SC38_TRI_YES;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "V1-R3 client song ngoai handle -> BAT THUONG");
    // het ngan sach / anh sau thieu -> KHONG RO, chan DU
    n = neg(0); n.negSeenLive = SC38_TRI_UNKNOWN;
    SC38Sample x[2] = { pos(SC38_ROLE_FRONT), n };
    CHECK(SC38Classify(&n) == SC38_N_UNCLEAR && SC38BlockVerdict(x, 2, 0, 0, NULL) == SC38_V_MOHO, "V1-R3 thieu anh sau -> MO HO");
    // bang chung song roi het ngan sach/ngoai le: van BAT THUONG
    n = neg(0); n.negSeenLive = SC38_TRI_YES; n.threw = 1;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "V1-R3 bang chung song giu qua ngoai le");
    // anh sau cua mau DUONG truoc do thay client song cua bundle am -> BAT THUONG o mau do, dung, khong goi am
    SC38Sample out[3];
    SC38RunInfo info;
    FakeRun f;
    SC38Role roles[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = pos(SC38_ROLE_OTHER); f.res[1].negSeenLive = SC38_TRI_YES; f.res[2] = neg(0);
    SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    unsigned fl = 0;
    CHECK(f.calls == 2 && out[2].notRun && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_STOPPED), "V1-R3 song thay o anh sau mau truoc -> dung, khong goi am");
}

static void test_v1_r4_front_gate(void)
{
    SC38Sample out[3];
    SC38RunInfo info;
    unsigned fl = 0;
    FakeRun f;
    SC38Role roles[2] = { SC38_ROLE_FRONT, SC38_ROLE_NEG };
    // Doi chung ca 2 cua Codex: front truot kiem tra cuoi -> khong goi mau am
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.pre[0] = 0; f.res[1] = neg(0);
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 0 && !out[1].called && out[1].notRun && info.frontStop, "V1-R4 doi chung ca 2: calls=0");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO && (fl & SC38F_STOPPED), "V1-R4 MO HO, co DA DUNG");
    // PID doi nhung van duong (10 -> 11) -> khong goi
    long long expect[2] = { 10, 0 };
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.prePid[0] = 11; f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    SC38RunPlan(roles, expect, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 0 && out[0].precheckFail, "V1-R4 PID 10 -> 11 -> khong goi");
    CHECK(!SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, 11, 10) && SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, 10, 10), "V1-R4 PreAllows theo PID ky vong");
    // front do xong nhung khong dat -> dung, khong goi am
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[0].frontStill = 0; f.res[1] = neg(0);
    SC38RunPlan(roles, f.prePid, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && out[1].notRun && info.frontStop, "V1-R4 front khong dat -> dung");
    // mau khac mat dieu kien -> chi bo mau do, khong dung ca khoi
    SC38Role roles3[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles3, 3);
    f.pre[1] = 0; f.res[0] = pos(SC38_ROLE_FRONT); f.res[2] = neg(0);
    SC38RunPlan(roles3, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && !info.frontStop && out[1].precheckFail && out[2].called, "V1-R4 mau khac mat dieu kien khong dung khoi");
}

// Vong 2 (review 6387886305) R3a/R3b: tu anh sau loi -> co bang chung; LECH va bang chung song doc lap
static void test_v2_r3ab(void)
{
    SC38Role roles[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    const char *nm[5] = { "loi phan tu", "het ngan sach", "ngoai le", "anh du + LECH cung mau", "chi bang chung song" };
    for (int k = 0; k < 5; k++)
    {
        SC38Snap *p = snap_new(k == 4 ? 1 : 2);
        SC38SnapPut(p, 0, "com.n", 42, "n", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
        if (k < 3) SC38SnapFail(p, k == 0 ? SC38_SNAP_ELEM : k == 1 ? SC38_SNAP_BUDGET : SC38_SNAP_EXC, SC38_EL_NONE, 1);
        else if (k == 3) SC38SnapPut(p, 1, "com.b", 101, "b", 1, SC38_TRI_UNKNOWN, SC38_TRI_UNKNOWN);
        SC38SnapEnd(p);
        FakeRun f;
        memset(&f, 0, sizeof(f));
        fake_defaults(&f, roles, 3);
        f.res[0] = pos(roles[0]); f.res[1] = pos(roles[1]); f.res[2] = neg(0);
        f.res[1].negSeenLive = SC38SnapPostLive(p, "com.n"); // R3a: dung ham cua anh sau (nhu ObjC)
        if (k < 3) f.res[1].uniqueScene = SC38_CMP_UNKNOWN;
        if (k == 3) f.res[1].f[0] = SC38_CMP_MISMATCH;
        if (k == 1) f.pre[2] = 0;
        SC38Sample out[3];
        SC38RunInfo info;
        unsigned fl = 0;
        SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
        SC38Verdict v = SC38BlockVerdict(out, 3, 0, k == 1, &fl);
        char msg[96];
        snprintf(msg, sizeof msg, "V2-R3 ca %d (%s): khong goi am, BAT THUONG, DA DUNG", k, nm[k]);
        CHECK(!out[2].called && f.calls == 2 && (fl & SC38F_ANOMALY) && (fl & SC38F_STOPPED), msg);
        snprintf(msg, sizeof msg, "V2-R3 ca %d (%s): LECH/SAI dung ky vong", k, nm[k]);
        CHECK(k == 3 ? ((fl & SC38F_LECH) && v == SC38_V_SAI) : (!(fl & SC38F_LECH) && v == SC38_V_BATTHUONG), msg);
        free(p);
    }

    // SC38SnapPostLive: vang mat van doi anh tron ven; tieu chi anh truoc (SC38SnapLive) khong doi
    SC38Snap *s = snap_new(2);
    SC38SnapPut(s, 0, "com.n", 42, "n", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapFail(s, SC38_SNAP_EXC, SC38_EL_NONE, 1);
    CHECK(SC38SnapPostLive(s, "com.n") == SC38_TRI_YES, "V2-R3a anh sau thieu, co bang chung duong -> YES");
    CHECK(SC38SnapPostLive(s, "com.x") == SC38_TRI_UNKNOWN, "V2-R3a anh sau thieu, khong thay -> KHONG RO (khong chung nhan vang mat)");
    CHECK(SC38SnapLive(s, "com.n") == SC38_TRI_UNKNOWN, "V2-R3a anh truoc giu tieu chi cu (thieu -> KHONG RO)");
    CHECK(SC38SnapPostLive(s, "") == SC38_TRI_UNKNOWN && SC38SnapPostLive(NULL, "com.n") == SC38_TRI_UNKNOWN, "V2-R3a bundle/anh khong hop le -> KHONG RO");
    free(s);
    s = snap_new(1);
    SC38SnapPut(s, 0, "com.b", 101, "b", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapEnd(s);
    CHECK(SC38SnapPostLive(s, "com.n") == SC38_TRI_NO, "V2-R3a anh sau tron ven, vang mat -> NO");
    free(s);
    s = snap_new(2);
    SC38SnapPut(s, 0, "com.b", 101, "b", 1, SC38_TRI_NO, SC38_TRI_NO);
    SC38SnapPut(s, 1, "com.n", 0, "n", 1, SC38_TRI_NO, SC38_TRI_NO); // PID khong hop le -> khong ghi
    SC38SnapEnd(s);
    CHECK(SC38SnapPostLive(s, "com.n") == SC38_TRI_UNKNOWN, "V2-R3a phan tu chua xac thuc khong tinh la bang chung");
    free(s);

    // R3b: khong suy LECH tu mau khong on dinh; LECH ca khi ket qua phan loai la BAT THUONG
    SC38Sample a = pos(SC38_ROLE_OTHER);
    a.f[2] = SC38_CMP_MISMATCH; a.negSeenLive = SC38_TRI_YES; a.pidStable = 0;
    SC38Sample x[3] = { pos(SC38_ROLE_FRONT), a, neg(0) };
    unsigned fl = 0;
    CHECK(SC38BlockVerdict(x, 3, 0, 0, &fl) == SC38_V_BATTHUONG && !(fl & SC38F_LECH) && (fl & SC38F_ANOMALY), "V2-R3b PID khong on dinh -> khong LECH, van BAT THUONG");
    a.pidStable = 1; a.identityTyped = 0; x[1] = a;
    CHECK(SC38BlockVerdict(x, 3, 0, 0, &fl) == SC38_V_BATTHUONG && !(fl & SC38F_LECH), "V2-R3b identity sai lop -> khong LECH");
    a.identityTyped = 1; x[1] = a;
    CHECK(SC38Classify(&a) == SC38_S_ANOMALY && SC38BlockVerdict(x, 3, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_LECH) && (fl & SC38F_ANOMALY), "V2-R3b LECH + song -> SAI kem BAT THUONG");
    a.negSeenLive = SC38_TRI_YES; a.called = 0; x[1] = a;
    CHECK(!SC38SampleNegLiveEvidence(&a) && !SC38SampleLechEvidence(&a), "V2-R3b khong goi -> khong co bang chung");
    SC38Sample m = neg(1); m.f[0] = SC38_CMP_MISMATCH; m.pidStable = 1; // du dieu kien khac, chi khac vai tro
    CHECK(!SC38SampleLechEvidence(&m), "V2-R3b mau am khong co LECH");
}

// ======================= NV-03A.2 =======================
// Mo phong vong lap SC38TakeSnap (ObjC) bang DUNG ham quyet dinh cua ma that (SC38SnapElem / SC38SnapElemThrew):
// 'L' = LIVE (bundle, pid, ident), 'N' = NIL, 'U' = client khac nil thieu truong (bundle rong), 'R' = UNREAD,
// 'X' = LIVE roi NEM khi doc trang thai hien thi (truoc PutEx), 'T' = NEM truoc khi biet trang thai.
typedef struct { char kind; const char *b; long long pid; const char *id; } A2El;
static SC38Snap *a2_snap(const A2El *e, int n)
{
    SC38Snap *s = snap_new(n);
    for (int i = 0; i < n; i++)
    {
        switch (e[i].kind)
        {
            case 'R': SC38SnapElem(s, i, SC38_ES_UNREAD, SC38_EL_UNREAD, NULL, 0, NULL); break;
            case 'N': SC38SnapElem(s, i, SC38_ES_NIL, SC38_EL_NILCLIENT, NULL, 0, NULL); break;
            case 'U': SC38SnapElem(s, i, SC38_ES_LIVE, SC38_EL_UNREAD, "", 5, "u"); break;
            case 'T': SC38SnapElemThrew(s, i, 0); break;
            case 'X': if (SC38SnapElem(s, i, SC38_ES_LIVE, SC38_EL_UNREAD, e[i].b, e[i].pid, e[i].id)) SC38SnapElemThrew(s, i, 1); else SC38SnapElemThrew(s, i, 1); break;
            default:
                if (SC38SnapElem(s, i, SC38_ES_LIVE, SC38_EL_UNREAD, e[i].b, e[i].pid, e[i].id))
                    SC38SnapPutEx(s, i, e[i].b, e[i].pid, e[i].id, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO, SC38_TRI_NO);
        }
    }
    SC38SnapEnd(s);
    return s;
}

static void test_a2_snapshot_order(void)
{
    // P1-3 / muc 9.1: dao thu tu loi/LIVE, ke ca loi o phan tu cuoi
    A2El o1[2] = {{'N', 0, 0, 0}, {'L', "com.n", 42, "n"}};
    A2El o2[2] = {{'L', "com.n", 42, "n"}, {'N', 0, 0, 0}};
    A2El o3[3] = {{'L', "com.b", 101, "b"}, {'L', "com.n", 42, "n"}, {'U', 0, 0, 0}};
    A2El o4[3] = {{'R', 0, 0, 0}, {'U', 0, 0, 0}, {'L', "com.n", 42, "n"}};
    SC38Snap *a = a2_snap(o1, 2), *b = a2_snap(o2, 2), *c = a2_snap(o3, 3), *d = a2_snap(o4, 3);
    CHECK(!SC38SnapComplete(a) && !SC38SnapComplete(b) && !SC38SnapComplete(c) && !SC38SnapComplete(d), "A2-9.1 moi ca co loi -> khong chung nhan anh du");
    CHECK(SC38SnapPostLive(a, "com.n") == SC38_TRI_YES && SC38SnapPostLive(b, "com.n") == SC38_TRI_YES &&
          SC38SnapPostLive(c, "com.n") == SC38_TRI_YES && SC38SnapPostLive(d, "com.n") == SC38_TRI_YES, "A2-9.1 LIVE am giu YES o anh sau du truoc hay sau loi");
    CHECK(SC38SnapLive(a, "com.n") == SC38_TRI_UNKNOWN && SC38SnapLive(b, "com.n") == SC38_TRI_UNKNOWN, "A2-9.1 anh truoc giu A.1: thieu -> KHONG RO ca khi da thay LIVE");
    CHECK(SC38SnapHasApp(b, "com.n", 42) == SC38_TRI_UNKNOWN, "A2-9.1 SnapHasApp khong doi (anh thieu -> KHONG RO)");
    CHECK(a->firstBadIndex == 0 && a->firstBad == SC38_EL_NILCLIENT && b->firstBadIndex == 1 && c->firstBadIndex == 2 && d->firstBad == SC38_EL_UNREAD, "A2-9.1 giu loi dau");
    CHECK(a->n == 0 && a->nx == 1 && b->n == 1 && b->nx == 1 && c->n == 2 && c->nx == 2 && d->n == 0 && d->nx == 1, "A2-9.1 el[] chi truoc loi dau; moi LIVE da xac thuc -> vung bang chung");
    CHECK(d->visited == 3 && d->nUnread == 1 && d->nUnverified == 1 && d->nLive == 1 && d->nNil == 0, "A2-3.1 thong ke 4 trang thai tach biet (UNVERIFIED khong roi sang NIL)");
    CHECK(SC38SnapPostLive(a, "com.x") == SC38_TRI_UNKNOWN, "A2-9.1 vung bo sung khong bao gio cho NO");
    CHECK(SC38SnapCount(a, "com.n", NULL) == 0, "A2-9.1 vung bang chung khong vao dem/ghep scene");
    CHECK(d->firstBad == SC38_EL_UNREAD && c->firstBad == SC38_EL_BADBUNDLE, "A2-3.1 client khac nil thieu bundle -> UNVERIFIED (BADBUNDLE), khong NIL");
    int fi = -1;
    CHECK(SC38SnapForeground(b, &fi) == SC38_FG2_UNKNOWN && !SC38ShouldCall(b, 1, 1) && !SC38ShouldCall(a, 1, 1), "A2 anh truoc co NIL -> nguon 2 KHONG RO, 0 lan goi du co front + am");
    free(a); free(b); free(c); free(d);

    // EvidenceLive: dau vao hop le, gioi han; SnapElem dem 1 lan
    SC38Snap *s = snap_new(2);
    CHECK(SC38SnapEvidenceLive(s, "", 5, "a") == 0 && SC38SnapEvidenceLive(s, "com.a", 0, "a") == 0 && SC38SnapEvidenceLive(s, "com.a", 5, "") == 0, "A2 EvidenceLive tu choi dau vao khong hop le");
    CHECK(SC38SnapEvidenceLive(s, "com.a", 5, "a") == 1 && s->nx == 1, "A2 EvidenceLive ghi khi hop le (ca khi anh con OK)");
    s->nx = SC38_SNAP_MAX;
    CHECK(SC38SnapEvidenceLive(s, "com.b", 6, "b") == 0, "A2 EvidenceLive giu tran");
    free(s);
    s = snap_new(2);
    CHECK(SC38SnapElem(s, 0, SC38_ES_LIVE, SC38_EL_UNREAD, "com.a", 5, "a") == 1 && s->nLive == 1 && s->nx == 1 && s->status == SC38_SNAP_OK, "A2 SnapElem LIVE truoc loi: doc tiep, da ghi bang chung");
    SC38SnapElemThrew(s, 0, 1);
    CHECK(s->nLive == 1 && s->nUnread == 0 && s->visited == 1 && s->status == SC38_SNAP_ELEM, "A2-R1 nem sau khi da dem: khong dem hai lan, phan tu thanh loi");
    CHECK(SC38SnapElem(s, 1, SC38_ES_LIVE, SC38_EL_UNREAD, "com.b", 6, "b") == 0 && s->nx == 2, "A2 SnapElem LIVE sau loi: khong doc them, van ghi bang chung");
    free(s);
    s = snap_new(1);
    SC38SnapElemThrew(s, 0, 0);
    CHECK(s->nUnread == 1 && s->visited == 1 && s->firstBad == SC38_EL_THREW && !s->scanAborted, "A2-R1 nem truoc khi biet trang thai: UNREAD, ma trung tinh, khong dung duyet");
    CHECK(strcmp(SC38ElemName(SC38_EL_THREW), "ngoai le / khong doc duoc") == 0, "A2 ngoai le ghi trung tinh, khong ghi thieu API");
    free(s);
    s = snap_new(3);
    SC38SnapElem(s, 0, SC38_ES_NIL, SC38_EL_NILCLIENT, NULL, 0, NULL);
    SC38SnapAbort(s, SC38_SNAP_EXC, 1);
    CHECK(s->scanAborted && s->status == SC38_SNAP_ELEM && s->firstBad == SC38_EL_NILCLIENT, "A2 loi duyet tap: dung doc, giu loi dau");
    free(s);

    // 200 / 201 phan tu
    s = snap_new(201);
    CHECK(s->status == SC38_SNAP_TOOMANY && !SC38SnapFullyVisited(s), "A2 201 phan tu -> vuot tran, khong 'duyet het'");
    free(s);
    s = snap_new(200);
    for (int i = 0; i < 200; i++) { char bb[32]; snprintf(bb, sizeof bb, "com.x%d", i); SC38SnapNoteState(s, SC38_ES_LIVE); SC38SnapPutEx(s, i, bb, 100 + i, bb, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_YES, SC38_TRI_NO, SC38_TRI_NO); }
    SC38SnapEnd(s);
    CHECK(SC38SnapComplete(s) && SC38SnapFullyVisited(s), "A2 200 phan tu LIVE -> tron ven, duyet het");
    s->scanAborted = 1;
    CHECK(!SC38SnapFullyVisited(s), "A2 dung giua chung -> khong 'duyet het'");
    free(s);
    s = snap_new(3);
    SC38SnapNoteState(s, SC38_ES_LIVE); SC38SnapNoteState(s, SC38_ES_NIL);
    CHECK(!SC38SnapFullyVisited(s), "A2 xet 2/3 (tap doi trong luc duyet) -> khong 'duyet het'");
    free(s);
    s = snap_new(201);
    s->visited = 201;
    CHECK(!SC38SnapFullyVisited(s), "A2 vuot tran du da xet -> khong 'duyet het'");
    free(s);
    s = snap_new(3);
    SC38SnapNoteState(s, SC38_ES_NIL); SC38SnapFail(s, SC38_SNAP_ELEM, SC38_EL_NILCLIENT, 0);
    SC38SnapFail(s, SC38_SNAP_BUDGET, SC38_EL_NONE, 1); s->scanAborted = 1;
    CHECK(!SC38SnapFullyVisited(s) && s->status == SC38_SNAP_ELEM, "A2 het ngan sach sau loi dau: giu loi dau, khong 'duyet het', khong suy vang mat");
    CHECK(SC38SnapPostLive(s, "com.n") == SC38_TRI_UNKNOWN, "A2 het ngan sach -> anh sau KHONG RO (khong NO)");
    free(s);
}

// Vong 2 R1: doi chung cua Codex - LIVE am phai giu YES o ca hai nhanh (nem truoc PutEx / NIL truoc)
static void test_a2_r1(void)
{
    A2El x0[2] = {{'X', "com.n", 42, "n"}, {'L', "com.f", 7, "f"}};   // LIVE am, settings nem truoc PutEx
    A2El x1[2] = {{'N', 0, 0, 0}, {'L', "com.n", 42, "n"}};            // NIL truoc, LIVE am sau
    A2El x2[3] = {{'T', 0, 0, 0}, {'L', "com.n", 42, "n"}, {'L', "com.f", 7, "f"}}; // clientProcess nem truoc LIVE am
    A2El x3[3] = {{'L', "com.f", 7, "f"}, {'X', "com.n", 42, "n"}, {'N', 0, 0, 0}};
    SC38Snap *p[4] = { a2_snap(x0, 2), a2_snap(x1, 2), a2_snap(x2, 3), a2_snap(x3, 3) };
    for (int k = 0; k < 4; k++)
    {
        char m[80];
        snprintf(m, sizeof m, "A2-R1 ca %d: LIVE am giu YES, anh khong du, nLive dem dung", k);
        int expLive = k == 0 ? 2 : k == 1 ? 1 : 2;
        CHECK(SC38SnapPostLive(p[k], "com.n") == SC38_TRI_YES && !SC38SnapComplete(p[k]) && p[k]->nLive == expLive && !p[k]->scanAborted, m);
    }
    CHECK(p[0]->n == 0 && p[0]->firstBad == SC38_EL_THREW && p[0]->firstBadIndex == 0, "A2-R1 nem o phan tu dau: el[] rong, loi dau dung vi tri");
    CHECK(p[2]->nUnread == 1 && p[2]->firstBadIndex == 0, "A2-R1 nem truoc trang thai: UNREAD o vi tri 0");
    for (int k = 0; k < 4; k++) free(p[k]);

    // Luong that 9.2 voi cac anh sau tren: mau OTHER va FRONT, co/khong LECH
    SC38Role roles[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    for (int which = 0; which < 2; which++)
        for (int ord = 0; ord < 2; ord++)
            for (int lech = 0; lech < 3; lech++)
            {
                A2El y0[2] = {{'T', 0, 0, 0}, {'L', "com.n", 42, "n"}};
                A2El y1[2] = {{'X', "com.n", 42, "n"}, {'T', 0, 0, 0}};
                SC38Snap *post = a2_snap(ord ? y1 : y0, 2);
                FakeRun f;
                memset(&f, 0, sizeof(f));
                fake_defaults(&f, roles, 3);
                f.res[0] = pos(roles[0]); f.res[1] = pos(roles[1]); f.res[2] = neg(0);
                int si = which; // 0: anh sau cua mau FRONT, 1: cua mau OTHER
                f.res[si].negSeenLive = SC38SnapPostLive(post, "com.n");
                if (lech == 1) f.res[1].f[1] = SC38_CMP_MISMATCH;  // LECH tren OTHER (mau chua goi bi bo qua khi FRONT dung)
                if (lech == 2) f.res[si].f[1] = SC38_CMP_MISMATCH; // LECH tren chinh mau co anh sau (FRONT hoac OTHER)
                SC38Sample out[3];
                SC38RunInfo info;
                unsigned fl = 0;
                SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
                SC38Verdict v = SC38BlockVerdict(out, 3, 0, 0, &fl);
                char m[96];
                snprintf(m, sizeof m, "A2-R1 luong: anh sau %s thu tu %d lech %d -> dung, BAT THUONG", which ? "OTHER" : "FRONT", ord, lech);
                CHECK(!out[2].called && f.calls == si + 1 && (fl & SC38F_ANOMALY) && (fl & SC38F_STOPPED), m);
                snprintf(m, sizeof m, "A2-R1 luong: anh sau %s thu tu %d lech %d -> SAI chi khi LECH hop le da goi", which ? "OTHER" : "FRONT", ord, lech);
                CHECK((lech == 2 || (lech == 1 && which)) ? (v == SC38_V_SAI && (fl & SC38F_LECH)) : (v == SC38_V_BATTHUONG && !(fl & SC38F_LECH)), m);
                free(post);
            }
}

// Vong 2 R3: chot truoc khi gui getter
static void test_a2_gate(void)
{
    CHECK(SC38AttrGate(1, 1, "@16@0:8") == SC38_AS_OK, "A2-R3 du ca ba -> goi");
    CHECK(SC38AttrGate(1, 0, "@16@0:8") == SC38_AS_CONFLICT, "A2-R3 co method nhung khong dap ung -> khong goi, khong ket luan thieu");
    CHECK(SC38AttrGate(0, 1, NULL) == SC38_AS_CONFLICT, "A2-R3 dap ung (forward) khong co method -> khong goi, khong thieu");
    CHECK(SC38AttrGate(0, 0, NULL) == SC38_AS_ABSENT, "A2-R3 khong method + khong dap ung -> THIEU");
    CHECK(SC38AttrGate(1, 1, "@24@0:8") == SC38_AS_BADSIG && SC38AttrGate(1, 1, "@@:") == SC38_AS_BADSIG &&
          SC38AttrGate(1, 1, NULL) == SC38_AS_BADSIG && SC38AttrGate(1, 1, "@16@0:8x") == SC38_AS_BADSIG, "A2-R3 encoding khac nguyen van ho so -> sai chu ky");
    SC38Attr *a = (SC38Attr *)calloc(1, sizeof(SC38Attr));
    SC38AttrNoteChain(a, 1, SC38_AS_CONFLICT);
    CHECK(!SC38AttrAbsentConfirmed(a) && a->step[1][SC38_AS_CONFLICT] == 1, "A2-R3 mau thuan khong la THIEU");
    free(a);
}

// Vong 2 R2 + sua tap trung: chi quan sat khi anh truoc da chac chan thieu
// Mo hinh chi phi theo luot tang ops cua ma (phan vi du doi chung cua Codex): pre T phan tu; neu anh truoc tron ven
// thi co 3 lan goi duong + 1 am, moi anh sau co kich thuoc DOC LAP (vd 200/200/165). Tra so luot doc toi LIVE am cuoi.
static long a2_model(int preT, int preFailAt, const int *postT, int nPost, long *obsOut)
{
    long ops = 5, obs = 0; // 4 chot dau + allScenes
    int failed = 0;
    for (int i = 0; i < preT; i++)
    {
        ops += i ? 7 : 9;
        if (i == preFailAt) failed = 1;
        if (SC38ObsAllowed(ops + obs, 3000, preT - 1 - i, failed)) obs += SC38_OBS_CHAIN_COST;
    }
    ops += 6 + 4 + 8; // front, danh sach chay, chon mau
    if (!failed)
        for (int k = 0; k < nPost; k++) ops += 17 + 1 + (long)postT[k] * (k == 0 ? 7 : 4) + (k == 0 ? 2 : 0);
    if (obsOut) *obsOut = obs;
    return ops + obs;
}

static void test_a2_budget(void)
{
    const long M = 3000;
    // Anh truoc con co the tron -> KHONG BAO GIO quan sat (moi anh sau co the toi 200 phan tu)
    CHECK(!SC38ObsAllowed(0, M, 5, 0) && !SC38ObsAllowed(10, M, 0, 0), "A2-R2 anh truoc con co the tron -> khong quan sat (ky vong moi, 4.1)");
    CHECK(SC38ObsAllowed(10, M, 4, 1), "A2-R2 anh truoc da thieu, 6 scene -> cho phep");
    CHECK(!SC38ObsAllowed(0, M, 200, 1) && SC38ObsAllowed(0, M, 50, 1), "A2-R2 anh da thieu: du tru theo phan con lai");
    // Phan vi du cua Codex: anh truoc 6 LIVE (tron), anh sau 200/200/165 -> hai duong bat/tat thong ke GIONG NHAU, vua tran
    const int posts[3] = {200, 200, 165};
    long obs = -1;
    long withObs = a2_model(6, -1, posts, 3, &obs);
    CHECK(obs == 0 && withObs <= M, "A2-R2 phan vi du 6->200/200/165: khong quan sat, LIVE cuoi doc duoc trong tran");
    // Quet kich thuoc anh sau bien thien: anh truoc tron -> luon obs = 0 (duong bat == duong tat)
    int same = 1;
    for (int a = 0; a <= 200; a += 40) for (int b = 0; b <= 200; b += 50) for (int t2 = 1; t2 <= 30; t2 += 7)
    {
        const int pp[3] = {a, b, 200 - b};
        long o = -1;
        a2_model(t2, -1, pp, 3, &o);
        if (o != 0) same = 0;
    }
    CHECK(same, "A2-R2 anh truoc tron, moi chuoi kich thuoc anh sau -> khong ton ngan sach an toan");
    // Anh truoc thieu: chi quan sat sau loi dau, khong co anh sau; tong khong vuot tran (bat bien du tru)
    int inv = 1;
    for (int t2 = 1; t2 <= 200; t2 += 13)
        for (int f = 0; f < t2; f += 5)
        {
            long o = 0;
            long tot = a2_model(t2, f, posts, 3, &o);
            if (tot > M && o > 0) inv = 0;
        }
    CHECK(inv, "A2-R2 anh truoc thieu: quan sat khong day tong qua tran");
    // Bat bien cong thuc + bien chinh xac
    int mono = 1;
    for (int r = 0; r <= 200; r += 10)
    {
        int prev = 1;
        for (long ops = 0; ops <= M; ops += 25)
        {
            int now = SC38ObsAllowed(ops, M, r, 1);
            if (now && !prev) mono = 0;
            prev = now;
            if (now && ops + SC38_OBS_CHAIN_COST + SC38ObsReserve(r) > M) mono = 0;
        }
    }
    CHECK(mono, "A2-R2 cho phep chi khi ops + chuoi + du tru <= tran; don dieu theo ops");
    long r6 = SC38ObsReserve(4);
    CHECK(SC38ObsAllowed(M - r6 - SC38_OBS_CHAIN_COST, M, 4, 1) && !SC38ObsAllowed(M - r6 - SC38_OBS_CHAIN_COST + 1, M, 4, 1), "A2-R2 bien chinh xac: tinh ca chi phi chuoi");
    CHECK(SC38ObsReserve(-1) == SC38ObsReserve(0) && SC38ObsReserve(5) > SC38ObsReserve(0), "A2-R2 dau vao am duoc chan; du tru tang theo phan con lai");
}

static void test_a2_attr(void)
{
    SC38Attr *a = (SC38Attr *)calloc(1, sizeof(SC38Attr));
    A2El full[3] = {{'L', "com.a", 10, "a1"}, {'N', 0, 0, 0}, {'L', "com.b", 11, "b1"}};
    SC38Snap *pre = a2_snap(full, 3);
    CHECK(SC38SnapFullyVisited(pre) && !SC38SnapComplete(pre), "A2-9.3 duyet het khac anh tron ven A.1");
    CHECK(SC38AttrDecide(a, pre) == SC38_AV_THIEU && SC38AttrDecide(NULL, pre) == SC38_AV_THIEU, "A2-9.3 chua co gi -> THIEU");
    {
        SC38Attr *z = (SC38Attr *)calloc(1, sizeof(SC38Attr));
        SC38AttrNoteChain(z, 3, SC38_AS_OK); SC38AttrNoteNil(z, "com.a"); SC38AttrNoteLive(z, NULL, "com.b");
        CHECK(SC38AttrChainConfirmed(z) && SC38AttrDecide(z, pre) == SC38_AV_THIEU, "A2-9.3 quy duoc NIL nhung khong co LIVE khop -> THIEU");
        free(z);
    }
    SC38AttrNoteChain(a, 3, SC38_AS_OK); SC38AttrNoteLive(a, "com.a", "com.a");
    CHECK(SC38AttrChainConfirmed(a) && SC38AttrDecide(a, pre) == SC38_AV_THIEU, "A2-9.3 chuoi + LIVE khop nhung chua quy duoc NIL -> THIEU");
    SC38AttrNoteChain(a, 3, SC38_AS_OK); SC38AttrNoteNil(a, "com.a");
    CHECK(SC38AttrDecide(a, pre) == SC38_AV_DU, "A2-9.3 du: duyet het + chuoi + 1 LIVE khop + 1 NIL quy duoc");
    pre->scanAborted = 1;
    CHECK(SC38AttrDecide(a, pre) == SC38_AV_THIEU, "A2-9.3 khong duyet het -> THIEU");
    pre->scanAborted = 0;
    SC38AttrNoteLive(a, "com.x", "com.b");
    CHECK(a->liveMismatch == 1 && SC38AttrDecide(a, pre) == SC38_AV_DUNG, "A2-9.3 mot LIVE lech hop le -> DUNG, uu tien hon DU");
    free(a);

    a = (SC38Attr *)calloc(1, sizeof(SC38Attr));
    SC38AttrNoteChain(a, 1, SC38_AS_ABSENT);
    CHECK(SC38AttrAbsentConfirmed(a) && SC38AttrDecide(a, pre) == SC38_AV_DUNG && a->step[0][SC38_AS_OK] == 1 && a->step[1][SC38_AS_ABSENT] == 1, "A2-9.3 xac nhan thieu getter tren dung lop -> DUNG");
    free(a);
    const SC38AttrStep notAbsent[6] = {SC38_AS_BADSIG, SC38_AS_BADRECV, SC38_AS_NILRES, SC38_AS_BADRES, SC38_AS_EXC, SC38_AS_BUDGET};
    for (int k = 0; k < 6; k++)
    {
        a = (SC38Attr *)calloc(1, sizeof(SC38Attr));
        SC38AttrNoteChain(a, k % 3, notAbsent[k]);
        CHECK(!SC38AttrAbsentConfirmed(a) && SC38AttrDecide(a, pre) == SC38_AV_THIEU && !SC38AttrChainConfirmed(a), "A2-P1-1 sai chu ky/receiver/nil giua chuoi/sai ket qua/ngoai le/ngan sach khong chung minh vang mat");
        free(a);
    }
    a = (SC38Attr *)calloc(1, sizeof(SC38Attr));
    SC38AttrNoteLive(a, NULL, "com.a"); SC38AttrNoteLive(a, "", "com.a"); SC38AttrNoteNil(a, NULL); SC38AttrNoteNil(a, "");
    CHECK(a->liveUnread == 2 && a->liveMatch == 0 && a->liveMismatch == 0 && a->nilUnattr == 2 && a->nilAttr == 0 && a->nNilBid == 0, "A2-3.3 khong quy duoc -> dem rieng, khong khop/lech");
    a->nNilBid = SC38_SNAP_MAX;
    SC38AttrNoteNil(a, "com.z");
    CHECK(a->nilAttr == 1 && a->nNilBid == SC38_SNAP_MAX, "A2 giu tran danh sach NIL da quy");
    free(a);
    free(pre);

    // Muc 9.4: nhom, thu tu va "khong ap dung"
    const char oth[2][SC38_BID_MAX] = {"com.o", "com.p"};
    CHECK(SC38AttrGroupOf("com.f", "com.f", "com.f", "com.n", oth, 2) == SC38_AG_FRONT, "A2-9.4 trung front");
    CHECK(SC38AttrGroupOf("com.s", NULL, "com.s", "com.n", oth, 2) == SC38_AG_SRC1, "A2-9.4 trung nguon 1 khi front chua nhan");
    CHECK(SC38AttrGroupOf("com.s", "com.f", "com.s", "com.n", oth, 2) == SC38_AG_REST, "A2-9.4 da nhan front -> khong dung nguon 1");
    CHECK(SC38AttrGroupOf("com.n", NULL, NULL, "com.n", oth, 2) == SC38_AG_NEG && SC38AttrGroupOf("com.p", NULL, NULL, NULL, oth, 2) == SC38_AG_OTHER, "A2-9.4 trung mau am / mau khac");
    CHECK(SC38AttrGroupOf("com.apple.Music", NULL, NULL, NULL, oth, 0) == SC38_AG_APPLE && SC38AttrGroupOf("com.apple.Music", "com.apple.Music", NULL, NULL, oth, 0) == SC38_AG_FRONT, "A2-9.4 Apple khong dem chong (front truoc)");
    CHECK(SC38AttrGroupOf("vn.x", NULL, NULL, NULL, oth, 0) == SC38_AG_REST, "A2-9.4 khac");
    CHECK(!SC38AttrGroupApplicable(SC38_AG_FRONT, NULL, "com.s", NULL, 0) && SC38AttrGroupApplicable(SC38_AG_SRC1, NULL, "com.s", NULL, 0) &&
          !SC38AttrGroupApplicable(SC38_AG_SRC1, "com.f", "com.s", NULL, 0) && !SC38AttrGroupApplicable(SC38_AG_NEG, NULL, NULL, NULL, 0) &&
          !SC38AttrGroupApplicable(SC38_AG_OTHER, NULL, NULL, NULL, 0) && SC38AttrGroupApplicable(SC38_AG_APPLE, NULL, NULL, NULL, 0) &&
          SC38AttrGroupApplicable(SC38_AG_REST, NULL, NULL, NULL, 0), "A2-9.4 thieu moc -> khong ap dung");
}

// Muc 9.2: luong that - anh truoc tron, goi mau duong, anh sau co loi/NIL + LIVE mau am theo HAI thu tu
static void test_a2_flow(void)
{
    SC38Role roles[3] = { SC38_ROLE_FRONT, SC38_ROLE_OTHER, SC38_ROLE_NEG };
    for (int order = 0; order < 2; order++)
        for (int lech = 0; lech < 2; lech++)
        {
            A2El e0[2] = {{'N', 0, 0, 0}, {'L', "com.n", 42, "n"}};
            A2El e1[2] = {{'L', "com.n", 42, "n"}, {'N', 0, 0, 0}};
            SC38Snap *post = a2_snap(order ? e1 : e0, 2);
            FakeRun f;
            memset(&f, 0, sizeof(f));
            fake_defaults(&f, roles, 3);
            f.res[0] = pos(roles[0]); f.res[1] = pos(roles[1]); f.res[2] = neg(0);
            f.res[1].negSeenLive = SC38SnapPostLive(post, "com.n");
            if (lech) f.res[1].f[0] = SC38_CMP_MISMATCH;
            SC38Sample out[3];
            SC38RunInfo info;
            unsigned fl = 0;
            SC38RunPlan(roles, f.prePid, 3, fake_pre, fake_meas, &f, out, &info);
            SC38Verdict v = SC38BlockVerdict(out, 3, 0, 0, &fl);
            char m[96];
            snprintf(m, sizeof m, "A2-9.2 thu tu %d lech %d: dung truoc mau am, BAT THUONG + DA DUNG", order, lech);
            CHECK(!out[2].called && f.calls == 2 && (fl & SC38F_ANOMALY) && (fl & SC38F_STOPPED), m);
            snprintf(m, sizeof m, "A2-9.2 thu tu %d lech %d: SAI chi khi LECH hop le", order, lech);
            CHECK(lech ? (v == SC38_V_SAI && (fl & SC38F_LECH)) : (v == SC38_V_BATTHUONG && !(fl & SC38F_LECH)), m);
            free(post);
        }
    // NIL->LIVE (mo hinh hai anh doc lap): anh truoc neg NIL -> khong goi; anh sau neg LIVE -> YES
    A2El p0[2] = {{'L', "com.f", 7, "f"}, {'N', 0, 0, 0}};
    A2El q0[2] = {{'L', "com.f", 7, "f"}, {'L', "com.n", 42, "n"}};
    SC38Snap *p = a2_snap(p0, 2), *q = a2_snap(q0, 2);
    CHECK(!SC38ShouldCall(p, 1, 1) && SC38SnapLive(p, "com.n") == SC38_TRI_UNKNOWN && SC38SnapPostLive(q, "com.n") == SC38_TRI_YES, "A2-9.2 NIL->LIVE: anh truoc NIL -> 0 goi; anh sau LIVE -> YES");
    free(q);
    // LIVE->NIL: anh sau chi co NIL -> khong chung minh am song
    A2El r0[2] = {{'L', "com.f", 7, "f"}, {'N', 0, 0, 0}};
    q = a2_snap(r0, 2);
    CHECK(SC38SnapPostLive(q, "com.n") == SC38_TRI_UNKNOWN, "A2-9.2 LIVE->NIL: chi NIL o anh sau -> KHONG RO, khong YES");
    free(p); free(q);
}

int main(void)
{
    test_pid_and_strings();
    test_plan();
    test_classify_and_verdict();
    test_r1_negative_states();
    test_r2_runner();
    test_r3_incomplete();
    test_r5_scene_binding();
    test_r21_last_read_gates_call();
    test_r22_evidence_survives_exception();
    test_r23_stop_flag_last();
    test_a1_snapshot();
    test_a1_foreground();
    test_a1_binding_and_gate();
    test_a1_plan();
    test_v1_r1_display_role();
    test_v1_r2_front_still();
    test_v1_r3_neg_post();
    test_v1_r4_front_gate();
    test_v2_r3ab();
    test_a2_snapshot_order();
    test_a2_r1();
    test_a2_gate();
    test_a2_budget();
    test_a2_attr();
    test_a2_flow();
    printf("sc038_core_test: %d/%d dat\n", gTotal - gFail, gTotal);
    return gFail ? 1 : 0;
}
