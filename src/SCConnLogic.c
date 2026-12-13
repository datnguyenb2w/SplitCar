#include "SCConnLogic.h"
#include <stdio.h>

#define SC_SLOW_ROUNDS 12
#define SC_FAST_CHECKS 3

static void lg(const SCConnWorld *w, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
#include <stdarg.h>
static void lg(const SCConnWorld *w, const char *fmt, ...)
{
    if (!w->log) return;
    char buf[256];
    va_list ap; va_start(ap, fmt); vsnprintf(buf, sizeof buf, fmt, ap); va_end(ap);
    w->log(w->ctx, buf);
}

static int SCValidCar(const SCConnWorld *w, SCScreenRef s)
{
    return s && w->isListed(w->ctx, s) && !w->isDead(w->ctx, s) && w->isCar(w->ctx, s) == SCTriYes;
}

SCScreenRef SCConnFirstValidCar(const SCConnWorld *w)
{
    SCScreenRef list[16];
    int n = w->listScreens(w->ctx, list, 16);
    for (int i = 0; i < n; i++)
        if (!w->isDead(w->ctx, list[i]) && !w->isSuspect(w->ctx, list[i]) && w->isCar(w->ctx, list[i]) == SCTriYes) return list[i];
    return 0;
}

// Man hinh dang gan con dung duoc (khong bi nghi ngo); KHONG phai bang chung cam that (theo Bo)
static int SCUsable(const SCConnWorld *w, SCScreenRef s)
{
    return SCValidCar(w, s) && !w->isSuspect(w->ctx, s);
}

void SCConnOnStartup(SCConn *c, const SCConnWorld *w)
{
    unsigned gen = ++c->connectGen;
    c->pendingPref = 0;
    c->pendingStartup = 1;
    w->schedule(w->ctx, SCTimerConnect, 5.0, gen, 0, 0);
}

void SCConnOnConnect(SCConn *c, const SCConnWorld *w, SCScreenRef obj)
{
    // 0.2.5-7.3 (Codex 03 3.4b/c): man hinh CHAC CHAN khong phai xe -> khong dung toi the he / yeu cau dang cho
    if (obj && w->isCar(w->ctx, obj) == SCTriNo) { lg(w, "ket noi: man hinh %p khong phai xe -> bo qua", obj); return; }
    // Chi thong bao ket noi DUNG man hinh moi bo danh dau da ngat (iOS co the dung lai object)
    if (obj && w->isDead(w->ctx, obj)) { w->unmarkDead(w->ctx, obj); lg(w, "ket noi: bo danh dau da ngat %p", obj); }
    if (obj && w->isSuspect(w->ctx, obj)) { w->unmarkSuspect(w->ctx, obj); lg(w, "ket noi: bo nghi ngo %p (bang chung moi)", obj); }
    c->disconnectGen++;                         // co bang chung ket noi moi hon -> huy kiem tra ngat dang cho
    unsigned gen = ++c->connectGen;
    // 0.2.5-7.4: man hinh cua thong bao (Co hoac KHONG RO luc nay) la ung vien DUY NHAT; xac minh lai khi lich chay.
    // Khong co object -> khong co ung vien (khong quet danh sach).
    SCScreenRef pref = obj;
    c->pendingPref = pref;
    c->pendingStartup = 0;
    w->schedule(w->ctx, SCTimerConnect, 3.0, gen, 0, pref);
}

static void SCStartChain(SCConn *c, const SCConnWorld *w, SCTimerKind kind)
{
    unsigned gen = ++c->disconnectGen;
    c->checkSession = w->attachedSession(w->ctx);
    w->schedule(w->ctx, kind, 1.0, gen, 1, 0);
}

// 0.2.5-7.4 (fail-closed): thong bao ngat MO HO (khong object / KHONG RO) -> huy yeu cau ket noi dang cho va
// nghi ngo moi man hinh xe (hoac KHONG RO) dang co trong danh sach. Khong coi la da ngat.
static void SCAmbiguousDisconnect(SCConn *c, const SCConnWorld *w)
{
    if (c->pendingPref || c->pendingStartup) lg(w, "ngat mo ho: huy yeu cau ket noi dang cho");
    c->connectGen++; c->pendingPref = 0; c->pendingStartup = 0;
    SCScreenRef list[16];
    int n = w->listScreens(w->ctx, list, 16);
    for (int i = 0; i < n; i++)
        if (w->isCar(w->ctx, list[i]) != SCTriNo && !w->isSuspect(w->ctx, list[i])) w->markSuspect(w->ctx, list[i]);
}

void SCConnOnDisconnect(SCConn *c, const SCConnWorld *w, SCScreenRef obj)
{
    SCScreenRef att = w->attached(w->ctx);
    // 1. So con tro TRUOC MOI truy van khac (SC-039 C)
    if (obj && obj == c->pendingPref)
    {
        // 0.2.5-7.3 (Codex 03 3.3): huy dung yeu cau ket noi cua man hinh vua bao ngat
        c->connectGen++; c->pendingPref = 0;
        lg(w, "ngat: huy yeu cau ket noi dang cho cua %p", obj);
    }
    if (obj && att && obj == att)
    {
        c->disconnectGen++;
        w->teardown(w->ctx, "thong bao ngat dung man hinh xe", 1);
        return;
    }
    // 2. Thong bao ngat cho DUNG object nay la bang chung: luon danh dau, bat ke phan loai (Codex 03 3.3)
    if (obj) w->markDead(w->ctx, obj);
    SCTri car = obj ? w->isCar(w->ctx, obj) : SCTriUnknown;
    if (obj && car == SCTriNo)
    {
        lg(w, "ngat: man hinh %p chac chan khong phai xe -> bo qua (khong huy lich nao)", obj);
        return;
    }
    int ambiguous = !obj || car == SCTriUnknown;
    if (ambiguous) SCAmbiguousDisconnect(c, w);
    if (!att) { lg(w, "ngat: khong co cua so -> chi danh dau"); return; }
    if (obj && car == SCTriYes)
    {
        // Man hinh xe KHAC ngat. Danh gia man hinh dang gan; KHONG RO khong phai bang chung da ngat (3.4a)
        SCTri attCar = w->isCar(w->ctx, att);
        int listed = w->isListed(w->ctx, att), dead = w->isDead(w->ctx, att);
        if (listed && !dead && attCar == SCTriYes) { lg(w, "ngat: man hinh xe KHAC %p, man hinh dang gan van hop le -> giu nguyen", obj); return; }
        if (!listed || dead || attCar == SCTriNo)
        {
            c->disconnectGen++;
            w->teardown(w->ctx, "man hinh xe khac ngat va man hinh dang gan khong con hop le", 1);
            return;
        }
        lg(w, "ngat: man hinh xe khac %p; man hinh dang gan KHONG RO -> kiem tra lai phan loai", obj);
        SCStartChain(c, w, SCTimerRecheck);
        return;
    }
    SCStartChain(c, w, SCTimerDisconnect);
}


// 1 = da ket luan, 0 = chua chac
static int SCEvaluate(const SCConnWorld *w, const char *tag)
{
    SCScreenRef att = w->attached(w->ctx);
    if (!att) { lg(w, "%s: khong co cua so -> dung (duong ngat khong tao cua so)", tag); return 1; }
    if (!w->isListed(w->ctx, att)) { w->teardown(w->ctx, "man hinh dang gan khong con trong danh sach", 1); return 1; }
    if (w->isDead(w->ctx, att) || w->isCar(w->ctx, att) == SCTriNo) { w->teardown(w->ctx, "man hinh dang gan khong con la man hinh xe hop le", 1); return 1; }
    lg(w, "%s: man hinh dang gan van con -> chua chac", tag);
    return 0;
}

void SCConnOnTimer(SCConn *c, const SCConnWorld *w, SCTimerKind kind, unsigned gen, int attempt, SCScreenRef preferred)
{
    if (kind == SCTimerConnect)
    {
        if (gen != c->connectGen) { lg(w, "bo qua lich ket noi cu (the he %u)", gen); return; }
        int startup = c->pendingStartup;
        c->pendingPref = 0; c->pendingStartup = 0;
        // 0.2.5-7.4 (fail-closed): chi tao cua so tren man hinh cua CHINH thong bao ket noi, hoac quet danh sach
        // o lan khoi dong (chua co thong bao ngat mo ho nao). Danh sach + phan loai Co KHONG du lam bang chung.
        SCScreenRef s = startup ? SCConnFirstValidCar(w) : (SCUsable(w, preferred) ? preferred : 0);
        SCScreenRef att = w->attached(w->ctx);
        if (!s)
        {
            if (!att) { lg(w, "kiem tra ket noi: khong du bang chung -> khong tao cua so"); return; }
            if (SCUsable(w, att)) { lg(w, "kiem tra ket noi: ung vien khong hop le, giu cua so dang gan"); return; }
            // 3.4: man hinh dang gan tam KHONG RO thi giu, khong coi la da ngat
            if (w->isListed(w->ctx, att) && !w->isDead(w->ctx, att) && !w->isSuspect(w->ctx, att) && w->isCar(w->ctx, att) == SCTriUnknown)
            { lg(w, "kiem tra ket noi: man hinh dang gan KHONG RO -> giu nguyen"); return; }
            c->disconnectGen++;
            w->teardown(w->ctx, "kiem tra ket noi: man hinh dang gan khong con dung duoc", 1);
            return;
        }
        if (att == s)
        {
            if (w->attachedShown(w->ctx)) { lg(w, "kiem tra ket noi: giu cua so tren %p", s); return; }
            c->disconnectGen++;
            w->teardown(w->ctx, "cua so dang gan dang an -> dung lai", 0);
            w->attachWindow(w->ctx, s);
            return;
        }
        if (att) { c->disconnectGen++; w->teardown(w->ctx, "thay man hinh xe", 1); }  // man hinh cu coi la da ngat
        w->attachWindow(w->ctx, s);
        return;
    }
    if (gen != c->disconnectGen) { lg(w, "bo qua kiem tra ngat cu (the he %u)", gen); return; }
    unsigned sess = w->attachedSession(w->ctx);
    if (sess != c->checkSession) { lg(w, "bo qua lich cu cua phien #%u (phien hien tai #%u)", c->checkSession, sess); return; }
    char tag[48];
    if (kind == SCTimerRecheck)
    {
        SCScreenRef att = w->attached(w->ctx);
        if (!att) return;
        SCTri t = w->isCar(w->ctx, att);
        if (!w->isListed(w->ctx, att) || w->isDead(w->ctx, att) || t == SCTriNo) { w->teardown(w->ctx, "kiem tra lai: man hinh dang gan khong hop le", 1); return; }
        if (t == SCTriYes) { lg(w, "kiem tra lai %d/%d: man hinh dang gan hop le -> giu nguyen", attempt, SC_FAST_CHECKS); return; }
        if (attempt < SC_FAST_CHECKS) { w->schedule(w->ctx, SCTimerRecheck, 1.0, gen, attempt + 1, 0); return; }
        w->minimize(w->ctx, "man hinh dang gan van KHONG RO sau 3 lan");
        return;
    }
    if (kind == SCTimerDisconnect)
    {
        snprintf(tag, sizeof tag, "kiem tra ngat %d/%d", attempt, SC_FAST_CHECKS);
        if (SCEvaluate(w, tag)) return;
        if (attempt < SC_FAST_CHECKS) { w->schedule(w->ctx, SCTimerDisconnect, 1.0, gen, attempt + 1, 0); return; }
        w->minimize(w->ctx, "3 lan kiem tra van thay man hinh xe");
        w->schedule(w->ctx, SCTimerSlow, 5.0, gen, 1, 0);
        return;
    }
    snprintf(tag, sizeof tag, "theo doi them %d/%d", attempt, SC_SLOW_ROUNDS);
    if (SCEvaluate(w, tag)) return;
    if (attempt < SC_SLOW_ROUNDS) w->schedule(w->ctx, SCTimerSlow, 5.0, gen, attempt + 1, 0);
    else lg(w, "sau 60 giay van khong xac dinh duoc -> giu bong bong thu gon");
}

SCOutcome SCSummarizeSteps(const SCStep *steps, int n)
{
    SCOutcome o = SCOutcomeComplete;
    for (int i = 0; i < n; i++)
    {
        SCStepStatus s = steps[i].status;
        if (s == SCStepThrew || s == SCStepUnverified)
        {
            if (steps[i].essential) return SCOutcomeIncomplete;
            o = SCOutcomeCompleteRequested;
        }
        else if (s == SCStepRequested) o = SCOutcomeCompleteRequested;
    }
    return o;
}

int SCMayEndSession(int wasExpanded, SCOutcome o, int unresolved) { return wasExpanded && o != SCOutcomeIncomplete && !unresolved; }

const char *SCOutcomeName(SCOutcome o)
{
    switch (o)
    {
        case SCOutcomeComplete: return "HOAN TAT";
        case SCOutcomeCompleteRequested: return "HOAN TAT (co buoc chi gui yeu cau / canh bao phu)";
        default: return "CHUA HOAN TAT";
    }
}

const char *SCStepStatusName(SCStepStatus s)
{
    switch (s)
    {
        case SCStepVerified: return "da kiem tra";
        case SCStepRequested: return "da gui yeu cau";
        case SCStepSkipped: return "bo qua";
        case SCStepThrew: return "NEM NGOAI LE";
        default: return "CHUA DAT";
    }
}
