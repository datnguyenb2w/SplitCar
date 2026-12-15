// NV-03A (0.2.5-10): kiem thu loi C thuan cua do kho SC-038 trong src/SCSupport.mm.
// Chay doc lap (workflow khong doi):
//   cc  -std=c11   -Wall -Wextra -Werror -o /tmp/sc038 tests/sc038_core_test.c && /tmp/sc038
//   c++ -std=c++17 -Wall -Wextra -Werror -x c++ -o /tmp/sc038pp tests/sc038_core_test.c && /tmp/sc038pp
// Bang dau vao/ket qua bam theo danh sach doi chung cua Codex (Issue #7, issuecomment-7736485180, muc 4).
#define SC_SC038_CORE_ONLY 1
#include "../src/SCSupport.mm"

#include <stdio.h>

static int gFail = 0, gTotal = 0;
#define CHECK(cond, name) do { gTotal++; if (!(cond)) { gFail++; printf("FAIL %s (dong %d)\n", name, __LINE__); } } while (0)

static SC38AppRec rec(const char *b, SC38PidState pid, SC38Tri run, int apple)
{
    SC38AppRec r;
    r.bundle = b; r.pid = pid; r.inRunningList = run; r.isApple = apple;
    return r;
}

static SC38Sample pos(SC38Role role)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = role; s.called = 1;
    s.identityPresent = 1; s.identityTyped = 1; s.pidStable = 1; s.multi = SC38_MULTI_ONE; s.uniqueScene = SC38_CMP_MATCH;
    for (int i = 0; i < 4; i++) s.f[i] = SC38_CMP_MATCH;
    return s;
}

static SC38Sample neg(int present)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = SC38_ROLE_NEG; s.called = 1;
    s.identityPresent = present; s.identityTyped = present;
    s.negBefore = SC38_PID_NONE; s.negAfter = SC38_PID_NONE; s.negClient = SC38_CLIENT_NONE;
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
    SC38RunPlan(roles, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && info.calls == 2, "R2 dung sau bat thuong: chi 2 lan goi");
    CHECK(info.stopped && info.stoppedAfter == 1 && info.notRun == 1 && out[2].notRun, "R2 mau sau danh dau khong chay");
    CHECK(SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_STOPPED), "R2 khoi BAT THUONG, co DA DUNG");

    // Mau am mat dieu kien truoc goi (da co PID) -> khong goi mau do
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.pre[1] = 0;
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && info.precheckFail == 1 && out[1].precheckFail && !out[1].called, "R2 am mat dieu kien -> khong goi");
    CHECK(SC38Classify(&out[1]) == SC38_N_UNCLEAR && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_MOHO, "R2 thieu bang chung -> MO HO");

    // SAI va BAT THUONG cung luc: ket luan SAI nhung van giu co dung
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[0].f[1] = SC38_CMP_MISMATCH;
    f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK; f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, 3, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && SC38BlockVerdict(out, 3, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_STOPPED) && (fl & SC38F_ANOMALY), "R2 SAI van giu co dung");

    // Binh thuong: goi moi mau dung mot lan, pre duoc goi truoc moi lan
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 3);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0); f.res[2] = pos(SC38_ROLE_OTHER);
    SC38RunPlan(roles, 3, fake_pre, fake_meas, &f, out, &info);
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
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && info.calls == 1 && out[1].precheckFail && !out[1].called, "R2.1 am lan doc cuoi KHONG RO -> khong goi");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 am khong goi -> MO HO");

    // Lan doc cuoi cua mau am thay co tien trinh -> khong goi
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.preState[1] = SC38_PID_OK; f.prePid[1] = 77;
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && out[1].precheckFail && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 am co tien trinh luc doc cuoi -> khong goi, MO HO");

    // Mau duong: lan doc cuoi khong co tien trinh / PID khong hop le -> khong goi
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.preState[0] = SC38_PID_NONE;
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && out[0].precheckFail && !out[0].called, "R2.1 duong mat tien trinh luc doc cuoi -> khong goi");
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.prePid[0] = 0;
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 1 && out[0].precheckFail, "R2.1 duong PID 0 luc doc cuoi -> khong goi");

    // meas nhan dung ket qua cua lan doc cuoi lam du lieu "truoc" (khong doc lai)
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(f.calls == 2 && f.gotBefore[0] == SC38_PID_OK && f.gotPid[0] == 100 && f.gotBefore[1] == SC38_PID_NONE, "R2.1 truoc = lan doc cuoi");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_DU, "R2.1 ca hop le giu nguyen DU");

    // Chi dem lan thuc su cham ung vien: meas tra ve ma khong cham -> khong tinh, mau KHONG RO
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    f.res[1].called = 1; f.noTouch[1] = 1;
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(info.calls == 1 && !out[1].called && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_MOHO, "R2.1 chi dem lan cham that");
    CHECK(!SC38PreAllows(SC38_ROLE_NEG, SC38_PID_UNKNOWN, 0) && !SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, -1) &&
          SC38PreAllows(SC38_ROLE_NEG, SC38_PID_NONE, 0) && SC38PreAllows(SC38_ROLE_OTHER, SC38_PID_OK, 5), "R2.1 dieu kien goi theo vai tro");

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
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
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
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(info.stopped && info.notRun == 0 && out[1].stoppedHere, "R2.3 am cuoi bat thuong -> danh dau dung tai mau");
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_STOPPED) && (fl & SC38F_ANOMALY), "R2.3 co DA DUNG khi am o cuoi");
    // kem SAI
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[0].f[0] = SC38_CMP_MISMATCH; f.res[1] = neg(0); f.res[1].negAfter = SC38_PID_OK;
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_SAI && (fl & SC38F_STOPPED), "R2.3 SAI + am cuoi bat thuong -> van co DA DUNG");
    // khong bat thuong -> khong co co dung
    memset(&f, 0, sizeof(f));
    fake_defaults(&f, roles, 2);
    f.res[0] = pos(SC38_ROLE_FRONT); f.res[1] = neg(0);
    SC38RunPlan(roles, 2, fake_pre, fake_meas, &f, out, &info);
    CHECK(!info.stopped && SC38BlockVerdict(out, 2, 0, 0, &fl) == SC38_V_DU && !(fl & SC38F_STOPPED), "R2.3 binh thuong -> khong co DA DUNG");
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
    printf("sc038_core_test: %d/%d dat\n", gTotal - gFail, gTotal);
    return gFail ? 1 : 0;
}
