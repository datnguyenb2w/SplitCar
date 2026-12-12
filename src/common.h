// SplitCar - chia doi man hinh CarPlay.
// Phan "host app len man hinh CarPlay" duoc phat trien tu du an ma nguon mo
// carplay-cast (CarPlayEnable) cua Ethan Arbuckle, giay phep Apache 2.0.
#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

#define SCLog(fmt, ...) NSLog(@"[SplitCar] " fmt, ##__VA_ARGS__)

#define getIvar(object, ivar) [object valueForKey:ivar]
#define setIvar(object, ivar, value) [object setValue:value forKey:ivar]

#define objcInvokeT(a, b, t) ((t (*)(id, SEL))objc_msgSend)(a, NSSelectorFromString(b))
#define objcInvoke(a, b) objcInvokeT(a, b, id)
#define objcInvoke_1(a, b, c) ((id (*)(id, SEL, typeof(c)))objc_msgSend)(a, NSSelectorFromString(b), c)
#define objcInvoke_2(a, b, c, d) ((id (*)(id, SEL, typeof(c), typeof(d)))objc_msgSend)(a, NSSelectorFromString(b), c, d)
#define objcInvoke_3(a, b, c, d, e) ((id (*)(id, SEL, typeof(c), typeof(d), typeof(e)))objc_msgSend)(a, NSSelectorFromString(b), c, d, e)

// Nem exception neu API rieng tra ve sai -> bat lai va hien loi len man hinh xe de de bao loi
#define SCExpect(obj, type) \
    if (!(obj) || ![(obj) isKindOfClass:NSClassFromString(type)]) \
        [NSException raise:@"SplitCarUnexpectedObject" format:@"Can %@ nhung nhan %@ (%s:%d)", type, obj, __FILE__, __LINE__]

// Thong bao gui sang process cua app de ep huong xoay
#define SC_ORIENTATION_NOTIFICATION @"vn.splitcar.orientation"

// Luu cai dat (trong SpringBoard)
#define SC_PREFS_SUITE @"vn.splitcar"
#define kSCLeftApp   @"leftApp"
#define kSCRightApp  @"rightApp"
#define kSCRatio     @"ratio"      // 0 = 50/50, 1 = 60/40, 2 = 40/60
#define kSCFitMode   @"fitMode"    // YES = vua khung (app tu dan trang), NO = keo gian

#define SC_DOCK_WIDTH 56.0

// Bundle ID cua cac app dang duoc host tren CarPlay (khong cho vao nen / khoa)
NSMutableSet *SCHostedBundleIDs(void);

extern int (*orig_BKSDisplayServicesSetScreenBlanked)(int);
