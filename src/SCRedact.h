// SC-036 / SC-038.3 (0.2.5-7.2): bo loc dinh danh DUNG CHUNG cho file log va NSLog.
// Tach tu SCFileLog.mm, giu nguyen hai mau loc. Khong phu thuoc UIKit (de kiem thu hoi quy tren macOS).
#pragma once
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
BOOL SCRedactReady(void);                 // NO neu khong tao duoc bo loc
NSString *SCRedactString(NSString *s);    // UUID va chuoi hex >= 24 ky tu -> <id>; bo loc chua san sang -> cau co dinh
#ifdef SC_TEST
void SCRedactForceUnavailableForTest(BOOL v);
#endif
#ifdef __cplusplus
}
#endif
