#pragma once
#import <UIKit/UIKit.h>
#import "SCAppSlot.h"

UIScreen *SCCarPlayScreen(void);

// Cua so chia doi tren man hinh CarPlay
@interface SCSplitWindow : NSObject <SCAppSlotDelegate>

+ (instancetype)shared;                                 // nil neu chua tao
+ (void)carPlayConnectedToScreen:(UIScreen *)screen;    // tao (hoac dung lai neu man hinh khac) - SC-019/SC-028
+ (void)carPlayDisconnected;                            // huy tat ca

@property (nonatomic, readonly) NSArray<SCAppSlot *> *liveSlots;

- (void)expand;     // mo che do chia doi
- (void)minimize;   // dong app, chi con bong bong
- (BOOL)isHostingSceneHandle:(id)sceneHandle;

@end
