// NV-20261214-02 (SC-039): chan doan thu dong vong doi UIScreen / UIScene / UIWindow tren man hinh xe.
// Cong tac "diagScreenLife" trong vn.splitcar.plist, MAC DINH TAT. Doc mot lan moi lan SpringBoard khoi dong.
// Khi TAT: khong dang ky observer, khong tao timer, khong ghi dong log nao.
// Khi BAT: chi doc va ghi log. Khong thay doi quyet dinh ket noi/ngat, khong tao/an/go cua so,
// khong giu tham chieu manh moi toi UIScreen/UIWindow/UIScene.
#pragma once
#import <UIKit/UIKit.h>

#define kSCDiagScreenLife @"diagScreenLife"

#ifdef __cplusplus
extern "C" {
#endif

BOOL SCDiagEnabled(void);
// Goi mot lan trong applicationDidFinishLaunching (dang ky observer S2/S3 dung mot lan moi tien trinh).
void SCDiagStart(void);
// S1: sau khi SpringBoard da xu ly thong bao ket noi / ngat cua UIScreen.
void SCDiagScreenNote(const char *kind, id object);
// S5 + bat dau bo lay mau S4 cho cua so #wid.
void SCDiagWindowBegan(UIWindow *window, UIScreen *screen, NSUInteger wid);
// Ket thuc phien chan doan cua cua so #wid (teardown hoac khong cong bo). Goi lap lai khong sao.
void SCDiagWindowEnded(NSUInteger wid, const char *why);

#ifdef __cplusplus
}
#endif
