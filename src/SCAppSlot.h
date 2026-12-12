#pragma once
#import <UIKit/UIKit.h>

@class SCAppSlot;

@protocol SCAppSlotDelegate <NSObject>
- (void)appSlotAppDidDie:(SCAppSlot *)slot;
@end

// Mot "o" tren man hinh CarPlay, host giao dien song cua 1 app.
@interface SCAppSlot : NSObject

@property (nonatomic, copy, readonly) NSString *bundleID;
@property (nonatomic, strong, readonly) UIView *containerView;
@property (nonatomic, strong, readonly) id appViewController;
@property (nonatomic, weak) id<SCAppSlotDelegate> delegate;

@property (nonatomic) BOOL fitMode;     // YES: bao app tu dan trang theo kich thuoc o; NO: keo gian
@property (nonatomic) CGFloat fitScale; // ti le thu nho khi fitMode (mac dinh 0.75)

- (instancetype)initWithBundleIdentifier:(NSString *)bundleID;
- (void)layoutInFrame:(CGRect)frame;
- (id)sceneHandle;
- (void)tearDown;

@end
