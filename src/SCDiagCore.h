// NV-20261214-02: phan logic thuan C cua chan doan (ngan sach log, cong ghi mau S4).
// Dung chung cho tweak (SCDiag.mm) va tests/diag_core_test.c. Khong phu thuoc UIKit.
#pragma once
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif

enum { SC_DIAG_MAX_LINES = 200, SC_DIAG_MAX_PER_SEC = 5 };

typedef struct {
    int lines;        // so dong da ghi (gom dong bao dat tran)
    long second;      // giay hien tai (floor(t))
    int inSecond;     // so dong da ghi trong giay hien tai
    int dropped;      // so dong bi bo vi qua tan suat, chua bao lai
    bool capped;      // da ghi dong bao dat tran
} SCDiagBudget;

typedef enum { SCDiagDeny = 0, SCDiagAllow = 1, SCDiagAllowCapNote = 2 } SCDiagVerdict;

void SCDiagBudgetInit(SCDiagBudget *b);
// Xin ghi mot dong luc t (giay, don dieu). Allow: ghi binh thuong. AllowCapNote: day la dong cuoi,
// ghi thong bao dat tran thay cho noi dung. Deny: khong ghi (da tinh vao dropped neu do tan suat).
SCDiagVerdict SCDiagBudgetRequest(SCDiagBudget *b, double t);
// Lay va xoa so dong bi bo (de bao kem dong ke tiep da ghi duoc).
int SCDiagBudgetTakeDropped(SCDiagBudget *b);

typedef struct { int inScreens; long act; int dc; long modes; } SCDiagSample;

typedef struct {
    bool haveWritten;      // da ghi it nhat mot mau
    SCDiagSample written;  // mau da GHI gan nhat
    bool pending;          // co mau khac 'written' chua ghi duoc
    double pendingSince;   // luc phat hien thay doi dau tien chua ghi
    double lastWriteT;     // luc ghi mau S4 gan nhat
    int lost;              // so lan thay doi khong ghi duoc (bi thay boi mau moi hon truoc khi ghi)
    SCDiagSample pendingSample;
} SCDiagS4;

void SCDiagS4Init(SCDiagS4 *s);
// Bat dau cua so moi: xoa trang thai mau nhung GIU moc ghi cuoi, de gioi han 1 dong S4/giay ap dung
// xuyen cua so (P2 vong 2 Codex).
void SCDiagS4NewWindow(SCDiagS4 *s);
bool SCDiagSampleEqual(const SCDiagSample *a, const SCDiagSample *b);
// Quan sat mau x luc t. Tra ve true neu NEN thu ghi ngay (mau khac mau da ghi va da qua >= 1 giay
// ke tu lan ghi truoc). Chua ghi thi giu 'pending' (khong danh dau da ghi).
bool SCDiagS4Observe(SCDiagS4 *s, const SCDiagSample *x, double t);
// Goi sau khi thu ghi. ok = dong da thuc su duoc ghi. Chi khi ok moi cap nhat 'written'.
void SCDiagS4Committed(SCDiagS4 *s, bool ok, double t);

// Ghi file rieng cho chan doan (NV-02, mo rong pham vi ngay 14/12/2026): hang doi va ngan sach byte
// TACH KHOI log an toan. Ham thuan, goi tren hang doi ghi file (noi tiep).
enum { SC_DIAG_FILE_MAX_PENDING = 32, SC_DIAG_FILE_MAX_BYTES = 64 * 1024, SC_DIAG_FILE_NOTE_RESERVE = 160 };
typedef enum { SCDiagFileWrite = 0, SCDiagFileCapNote = 1, SCDiagFileDrop = 2 } SCDiagFileVerdict;
// usedBytes: so byte chan doan da ghi trong file nay; lineLen: do dai dong (gom '\n').
// Write: ghi dong. CapNote: khong ghi dong, ghi mot dong bao het ngan sach (nam trong phan du tru) roi ngung.
// Drop: da het ngan sach truoc do.
SCDiagFileVerdict SCDiagFileAdmit(unsigned long long usedBytes, int capped, unsigned long long lineLen);

#ifdef __cplusplus
}
#endif
