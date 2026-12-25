// cc -std=c11 -Wall -Wextra -Werror -o /tmp/t tests/trial_logic_test.c && /tmp/t
#include <math.h>
#include <stdio.h>
#include "../src/SCTrialLogic.h"
static int n, ok;
#define CHECK(c, m) do { n++; if (c) ok++; else printf("FAIL %s\n", m); } while (0)
int main(void)
{
    CHECK(SCTrialIdentityOK("sceneID:vng.com.vn.zingmp3-lite-default", "vng.com.vn.zingmp3-lite"), "dung app da do");
    CHECK(!SCTrialIdentityOK("sceneID:com.a-b-default", "com.a"), "tien to cua app khac");
    CHECK(!SCTrialIdentityOK("sceneID:com.a-default", "com.a-b"), "bundle dai hon");
    CHECK(!SCTrialIdentityOK("sceneID:com.a-1234", "com.a"), "scene khong phai mac dinh");
    CHECK(!SCTrialIdentityOK("com.a-default", "com.a"), "thieu tien to");
    CHECK(!SCTrialIdentityOK("sceneIX:com.a-default", "com.a"), "sai tien to cung do dai");
    CHECK(!SCTrialIdentityOK("sceneID:com.b-default", "com.a"), "app khac cung do dai");
    CHECK(!SCTrialIdentityOK("sceneID:com.a-defaulx", "com.a"), "sai hau to cung do dai");
    CHECK(!SCTrialIdentityOK("sceneID:com.a-default-2", "com.a"), "thua duoi sau hau to");
    CHECK(!SCTrialIdentityOK("sceneID:-default", ""), "bundle rong");
    CHECK(!SCTrialIdentityOK(0, "com.a") && !SCTrialIdentityOK("x", 0), "nil");
    CHECK(SCTrialEncodingOK("@36@0:8@16B24@28"), "encoding da do");
    CHECK(!SCTrialEncodingOK("@32@0:8@16c24@24") && !SCTrialEncodingOK("@@:@B@") && !SCTrialEncodingOK(0), "encoding khac");
    CHECK(SCTrialSlotAllowed(1, 0) && !SCTrialSlotAllowed(1, 1), "ban 1: mot app");
    CHECK(SCTrialSlotAllowed(0, 1), "ngoai che do thu: khong doi hanh vi");
    CHECK(SCTrialGuardCalls(1, 0) && SCTrialGuardCalls(1, 1), "che do thu luon nhuong cuoc goi");
    CHECK(SCTrialGuardCalls(0, 1) && !SCTrialGuardCalls(0, 0), "ngoai che do thu: theo cong tac nhu cu");
    CHECK(!SCTrialExpired(0) && !SCTrialExpired(599.9) && SCTrialExpired(600) && SCTrialExpired(1e9), "gioi han 10 phut");
    CHECK(SCTrialExpired(-1) && SCTrialExpired(NAN), "dong ho loi -> thu nho");
    printf("trial_logic_test: %d/%d dat\n", ok, n);
    return ok == n ? 0 : 1;
}
