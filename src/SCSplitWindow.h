#pragma once
#import <UIKit/UIKit.h>
#import "SCAppSlot.h"

UIScreen *SCCarPlayScreen(void);            // man hinh xe dau tien CHUA bi danh dau da ngat
SCTri SCCarScreenTri(UIScreen *screen);      // SC-039 C: CO / KHONG / KHONG RO
BOOL SCIsCarScreen(UIScreen *screen);        // = SCCarScreenTri == CO
BOOL SCIsDeadScreen(UIScreen *screen);        // SC-039.1
BOOL SCIsSuspectScreen(UIScreen *screen);     // 0.2.5-7.4 fail-closed
void SCMarkScreenSuspect(UIScreen *screen);
void SCUnmarkScreenSuspect(UIScreen *screen);
void SCMarkScreenDisconnected(UIScreen *screen);
void SCScreenDidConnect(UIScreen *screen);

// Cua so chia doi tren man hinh CarPlay
@interface SCSplitWindow : NSObject <SCAppSlotDelegate>

+ (instancetype)shared;                                 // nil neu chua tao
+ (void)carPlayConnectedToScreen:(UIScreen *)screen;    // tao (hoac dung lai neu man hinh khac) - SC-019/SC-028
+ (void)carPlayDisconnected;                            // huy tat ca (ly do khong ro)
+ (void)carPlayDisconnectedWithReason:(NSString *)reason; // = markDead:YES
+ (void)carPlayDisconnectedWithReason:(NSString *)reason markDead:(BOOL)markDead; // SC-039: CHAC CHAN da ngat -> ket thuc phien, giai phong
+ (void)carPlayUncertainWithReason:(NSString *)reason;    // SC-039: KHONG CHAC -> chi thu nho, giu cua so
+ (UIScreen *)attachedCarScreen;
+ (NSUInteger)attachedSessionID;                       // 0.2.5-7.3: so phien #n cua cua so dang cong bo (0 neu khong co)
+ (BOOL)attachedShown;                                  // 0.2.5-7.3                        // man hinh xe ma cua so dang gan (nil neu khong co)

@property (nonatomic, readonly) NSArray<SCAppSlot *> *liveSlots;

- (void)expand;     // mo che do chia doi
- (void)minimize;   // dong app, chi con bong bong
- (BOOL)isHostingSceneHandle:(id)sceneHandle;

@end
