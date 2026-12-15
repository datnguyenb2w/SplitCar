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
    s.role = role;
    s.identityPresent = 1; s.identityTyped = 1; s.pidStable = 1; s.multi = SC38_MULTI_ONE;
    for (int i = 0; i < 4; i++) s.f[i] = SC38_CMP_MATCH;
    return s;
}

static SC38Sample neg(int present)
{
    SC38Sample s;
    memset(&s, 0, sizeof(s));
    s.role = SC38_ROLE_NEG;
    s.identityPresent = present; s.identityTyped = present; s.pidStable = 1;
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
    CHECK(SC38BlockVerdict(s, 4, 0, &fl) == SC38_V_DU && fl == 0, "du mau -> DU");
    s[3] = neg(1);
    CHECK(SC38Classify(&s[3]) == SC38_N_OLD && SC38BlockVerdict(s, 4, 0, &fl) == SC38_V_DU, "am co danh tinh cu van tinh rieng, DU");
    CHECK(SC38BlockVerdict(s, 2, 0, &fl) == SC38_V_MOHO && (fl & SC38F_NO_NEG), "thieu mau am -> MO HO");

    // khong co front
    SC38Sample nf[2] = { pos(SC38_ROLE_OTHER), neg(0) };
    CHECK(SC38BlockVerdict(nf, 2, 0, &fl) == SC38_V_MOHO && (fl & SC38F_NO_FRONT), "khong front -> MO HO");

    // mau rong
    CHECK(SC38BlockVerdict(s, 0, 0, &fl) == SC38_V_MOHO, "mau rong -> MO HO");

    // PID doi trong luc do
    SC38Sample a = pos(SC38_ROLE_FRONT); a.pidStable = 0;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "PID doi -> KHONG RO");
    a = pos(SC38_ROLE_FRONT); a.pidStable = 0; a.f[1] = SC38_CMP_MISMATCH;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "LECH tren mau khong on dinh khong tinh SAI");

    // hai scene cung PID
    a = pos(SC38_ROLE_FRONT); a.multi = SC38_MULTI_MANY;
    CHECK(SC38Classify(&a) == SC38_S_UNCLEAR, "nhieu scene -> KHONG RO");
    s[0] = a; s[3] = neg(0);
    CHECK(SC38BlockVerdict(s, 4, 0, &fl) == SC38_V_MOHO, "nhieu scene -> khoi MO HO");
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
    CHECK(SC38BlockVerdict(s, 4, 0, &fl) == SC38_V_SAI && (fl & SC38F_LECH) && (fl & SC38F_UNCLEAR), "LECH + KHONG RO -> SAI");
    // LECH tren mau 'khac' cung SAI du thieu mau am
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_OTHER); s[1].f[0] = SC38_CMP_MISMATCH;
    CHECK(SC38BlockVerdict(s, 2, 0, &fl) == SC38_V_SAI, "LECH xac thuc -> SAI du mau khac thieu");

    // bat thuong o mau am: tien trinh xuat hien / scene song
    SC38Sample n = neg(0); n.pidStable = 0;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "am: phat sinh tien trinh -> BAT THUONG");
    n = neg(1); n.liveScene = 1;
    CHECK(SC38Classify(&n) == SC38_S_ANOMALY, "am: scene co client song -> BAT THUONG");
    s[0] = pos(SC38_ROLE_FRONT); s[1] = n;
    CHECK(SC38BlockVerdict(s, 2, 0, &fl) == SC38_V_BATTHUONG && (fl & SC38F_ANOMALY), "bat thuong -> BAT THUONG, khong DU");
    n = neg(1); n.identityTyped = 0;
    CHECK(SC38Classify(&n) == SC38_N_UNCLEAR, "am sai kieu -> am KHONG RO");
    n = neg(0); n.threw = 1;
    CHECK(SC38Classify(&n) == SC38_N_UNCLEAR, "am ngoai le -> am KHONG RO");

    // cat vi gioi han: van danh dau; du mau thi khong lam MO HO, thieu mau thi MO HO
    s[0] = pos(SC38_ROLE_FRONT); s[1] = neg(0);
    CHECK(SC38BlockVerdict(s, 2, 1, &fl) == SC38_V_DU && (fl & SC38F_TRUNC), "cat nhung du mau bat buoc -> DU, co ghi cat");
    CHECK(SC38BlockVerdict(s, 1, 1, &fl) == SC38_V_MOHO && (fl & SC38F_TRUNC), "cat va thieu mau -> MO HO");

    // mau 'khac' KHONG RO du front va am deu dat -> MO HO (khong bo mau bat loi sau khi do)
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_OTHER); s[1].multi = SC38_MULTI_MANY; s[2] = neg(0);
    CHECK(SC38BlockVerdict(s, 3, 0, &fl) == SC38_V_MOHO && (fl & SC38F_UNCLEAR), "mau khac KHONG RO -> MO HO");

    // LECH va BAT THUONG cung luc -> SAI (thu tu uu tien), van ghi co bat thuong
    s[0] = pos(SC38_ROLE_FRONT); s[0].f[0] = SC38_CMP_MISMATCH;
    s[1] = neg(0); s[1].pidStable = 0;
    CHECK(SC38BlockVerdict(s, 2, 0, &fl) == SC38_V_SAI && (fl & SC38F_ANOMALY), "LECH + BAT THUONG -> SAI, co co bat thuong");

    // hai front hoac hai am -> MO HO (khong ghep nham)
    s[0] = pos(SC38_ROLE_FRONT); s[1] = pos(SC38_ROLE_FRONT); s[2] = neg(0);
    CHECK(SC38BlockVerdict(s, 3, 0, &fl) == SC38_V_MOHO, "hai front -> MO HO");

    CHECK(strcmp(SC38VerdictName(SC38_V_MOHO), "MO HO") == 0, "ten ket luan");
    CHECK(strcmp(SC38CmpName(SC38_CMP_UNKNOWN), "KHONG RO") == 0, "ten so sanh");
    CHECK(strcmp(SC38OutcomeName(SC38_S_OK), "KHOP DU") == 0, "ten ket qua");
}

int main(void)
{
    test_pid_and_strings();
    test_plan();
    test_classify_and_verdict();
    printf("sc038_core_test: %d/%d dat\n", gTotal - gFail, gTotal);
    return gFail ? 1 : 0;
}
