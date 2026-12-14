// cc -std=c11 -Wall -Wextra -Werror tests/diag_core_test.c src/SCDiagCore.c -lm -o /tmp/diag_core && /tmp/diag_core
// NV-20261214-02: kiem tra ngan sach log chan doan va cong ghi mau S4. Ket qua mong doi viet tay,
// khong suy ra tu ma dang kiem.
#include "../src/SCDiagCore.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

static int checks;
#define CHECK(e) do { ++checks; if (!(e)) { fprintf(stderr, "FAIL dong %d: %s\n", __LINE__, #e); exit(1); } } while (0)

static SCDiagSample S(int in, long act, int dc, long modes) { SCDiagSample x = {in, act, dc, modes}; return x; }

int main(void)
{
    // --- D2: toi da 5 dong/giay, dong thu 6 bi tu choi va duoc dem
    SCDiagBudget b; SCDiagBudgetInit(&b);
    for (int i = 0; i < 5; i++) CHECK(SCDiagBudgetRequest(&b, 10.1 + i * 0.1) == SCDiagAllow);
    CHECK(SCDiagBudgetRequest(&b, 10.95) == SCDiagDeny);
    CHECK(SCDiagBudgetRequest(&b, 10.99) == SCDiagDeny);
    CHECK(SCDiagBudgetTakeDropped(&b) == 2);
    CHECK(SCDiagBudgetTakeDropped(&b) == 0);
    CHECK(SCDiagBudgetRequest(&b, 11.0) == SCDiagAllow);      // giay moi
    CHECK(b.lines == 6);

    // --- D3: tran 200 dong cho ca lan chay, dong thu 200 la thong bao dat tran, sau do tu choi het
    SCDiagBudgetInit(&b);
    int allowed = 0, capNote = 0;
    for (int i = 0; i < 1000; i++) {
        SCDiagVerdict v = SCDiagBudgetRequest(&b, 100.0 + i * 0.25); // 4 dong/giay, khong vuong tan suat
        if (v == SCDiagAllow) allowed++;
        if (v == SCDiagAllowCapNote) capNote++;
    }
    CHECK(allowed == 199 && capNote == 1);
    CHECK(SCDiagBudgetRequest(&b, 5000.0) == SCDiagDeny);
    CHECK(SCDiagBudgetTakeDropped(&b) == 0);                  // dat tran khong tinh la "bo vi tan suat"

    // Thoi gian khong huu han -> tu choi
    SCDiagBudgetInit(&b);
    CHECK(SCDiagBudgetRequest(&b, NAN) == SCDiagDeny);
    CHECK(SCDiagBudgetRequest(&b, INFINITY) == SCDiagDeny);

    // --- D1: mau dau tien ghi ngay; mau khong doi khong ghi lai trong 70 giay
    SCDiagS4 s; SCDiagS4Init(&s);
    SCDiagSample A = S(1, 0, 1, 1), B = S(0, 0, 1, 1), C = S(0, 2, 0, 0);
    CHECK(SCDiagS4Observe(&s, &A, 1.0) == true);
    SCDiagS4Committed(&s, true, 1.0);
    for (int i = 1; i <= 70; i++) CHECK(SCDiagS4Observe(&s, &A, 1.0 + i) == false);
    CHECK(s.pending == false && s.lost == 0);

    // --- Muc 5 Codex: dong bi tu choi KHONG duoc danh dau da ghi
    CHECK(SCDiagS4Observe(&s, &B, 80.0) == true);
    SCDiagS4Committed(&s, false, 80.0);                        // ghi that bai (vd. bi ngan sach tu choi)
    CHECK(s.pending == true && s.pendingSince == 80.0);
    CHECK(SCDiagS4Observe(&s, &B, 81.0) == true);              // B on dinh van duoc thu lai
    SCDiagS4Committed(&s, true, 81.0);
    CHECK(SCDiagSampleEqual(&s.written, &B) && s.lost == 0);

    // --- 1 dong S4/giay theo thoi gian thuc: thay doi < 1 giay sau lan ghi -> cho
    CHECK(SCDiagS4Observe(&s, &C, 81.4) == false);
    CHECK(s.pending == true && s.pendingSince == 81.4);
    CHECK(SCDiagS4Observe(&s, &C, 82.05) == true);             // >= 1 giay, giu moc phat hien 81.4
    CHECK(s.pendingSince == 81.4);
    SCDiagS4Committed(&s, true, 82.05);

    // --- Thay doi bi thay truoc khi kip ghi -> dem mat
    CHECK(SCDiagS4Observe(&s, &A, 82.3) == false);             // A cho ghi
    CHECK(SCDiagS4Observe(&s, &B, 82.6) == false);             // A bi thay boi B -> mat 1
    CHECK(s.lost == 1);
    CHECK(SCDiagS4Observe(&s, &C, 82.8) == false);             // quay ve mau da ghi C -> B mat
    CHECK(s.lost == 2 && s.pending == false);

    // Chua ghi lan nao: mau dau tien luon duoc thu ghi
    SCDiagS4Init(&s);
    CHECK(SCDiagS4Observe(&s, &C, 0.0) == true);

    printf("PASS: %d kiem tra chan doan\n", checks);
    return 0;
}
