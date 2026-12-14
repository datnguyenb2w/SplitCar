#include "SCDiagCore.h"
#include <math.h>
#include <string.h>

void SCDiagBudgetInit(SCDiagBudget *b) { memset(b, 0, sizeof *b); b->second = -1; }

SCDiagVerdict SCDiagBudgetRequest(SCDiagBudget *b, double t)
{
    if (!b || b->capped || !isfinite(t)) return SCDiagDeny;
    long sec = (long)floor(t);
    if (sec != b->second) { b->second = sec; b->inSecond = 0; }
    if (b->inSecond >= SC_DIAG_MAX_PER_SEC) { b->dropped++; return SCDiagDeny; }
    b->inSecond++;
    b->lines++;
    if (b->lines >= SC_DIAG_MAX_LINES) { b->capped = true; return SCDiagAllowCapNote; }
    return SCDiagAllow;
}

int SCDiagBudgetTakeDropped(SCDiagBudget *b) { int d = b->dropped; b->dropped = 0; return d; }

void SCDiagS4Init(SCDiagS4 *s) { memset(s, 0, sizeof *s); s->lastWriteT = -1e18; }

bool SCDiagSampleEqual(const SCDiagSample *a, const SCDiagSample *b)
{
    return a->inScreens == b->inScreens && a->act == b->act && a->dc == b->dc && a->modes == b->modes;
}

bool SCDiagS4Observe(SCDiagS4 *s, const SCDiagSample *x, double t)
{
    if (s->haveWritten && SCDiagSampleEqual(x, &s->written))
    {
        // Quay ve mau da ghi: thay doi trung gian (neu co) khong duoc ghi -> tinh mat.
        if (s->pending) { s->lost++; s->pending = false; }
        return false;
    }
    if (!s->pending) { s->pending = true; s->pendingSince = t; }
    else if (!SCDiagSampleEqual(x, &s->pendingSample)) s->lost++; // mau cho ghi bi thay truoc khi ghi
    s->pendingSample = *x;
    return t - s->lastWriteT >= 1.0;
}

void SCDiagS4Committed(SCDiagS4 *s, bool ok, double t)
{
    if (!ok || !s->pending) return;
    s->written = s->pendingSample;
    s->haveWritten = true;
    s->pending = false;
    s->lastWriteT = t;
}

void SCDiagS4NewWindow(SCDiagS4 *s)
{
    double keep = s->lastWriteT;
    SCDiagS4Init(s);
    s->lastWriteT = keep;
}

SCDiagFileVerdict SCDiagFileAdmit(unsigned long long usedBytes, int capped, unsigned long long lineLen)
{
    if (capped) return SCDiagFileDrop;
    if (usedBytes + lineLen > (unsigned long long)(SC_DIAG_FILE_MAX_BYTES - SC_DIAG_FILE_NOTE_RESERVE)) return SCDiagFileCapNote;
    return SCDiagFileWrite;
}
