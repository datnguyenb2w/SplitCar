// NV-04 ban 1: quyet dinh thuan C cho che do thu chia doi (dung chung giua tweak va tests/trial_logic_test.c).
#pragma once
#include <string.h>

#define SC_TRIAL_MAX_SLOTS   1      // ban 1: toi da MOT app tren xe
#define SC_TRIAL_LIMIT_SEC   600.0  // tu thu nho sau 10 phut (rut cap khong co tin hieu, SC-039)
#define SC_TRIAL_TICK_SEC    5.0

// Danh tinh scene hop le: DUNG NGUYEN VAN "sceneID:<bundle>-default" (dang da do tren may, NV-03A).
// So nguyen van nen "com.a" khong the khop scene cua "com.a-b".
static inline int SCTrialIdentityOK(const char *ident, const char *bid)
{
    static const char pre[] = "sceneID:", suf[] = "-default";
    if (!ident || !bid || !*bid) return 0;
    size_t li = strlen(ident), lb = strlen(bid), lp = sizeof(pre) - 1, ls = sizeof(suf) - 1;
    return li == lp + lb + ls && memcmp(ident, pre, lp) == 0 &&
           memcmp(ident + lp, bid, lb) == 0 && memcmp(ident + lp + lb, suf, ls) == 0;
}

// Encoding cua ham thay the phai dung NGUYEN VAN so da do tren iOS 16.7.10.
static inline int SCTrialEncodingOK(const char *enc) { return enc && strcmp(enc, "@36@0:8@16B24@28") == 0; }

// Co duoc dat app vao mot ben khong, khi ben KIA dang co (1) / khong co (0) app.
static inline int SCTrialSlotAllowed(int trial, int otherPresent)
{
    return !trial || (otherPresent ? 1 : 0) < SC_TRIAL_MAX_SLOTS;
}

// Phai theo doi va nhuong cuoc goi khong. Che do thu: luon CO, bat ke cong tac da luu (NV04-R1).
static inline int SCTrialGuardCalls(int trial, int hookOn) { return trial || hookOn; }

// Het gio (hoac dong ho loi: am / NaN) -> thu nho.
static inline int SCTrialExpired(double elapsed) { return !(elapsed >= 0 && elapsed < SC_TRIAL_LIMIT_SEC); }
