#pragma once
#import <UIKit/UIKit.h>
#import "SCConnLogic.h"

@class SCAppSlot;

@protocol SCAppSlotDelegate <NSObject>
- (void)appSlotAppDidDie:(SCAppSlot *)slot;
@end

// Mot "o" tren man hinh CarPlay, host giao dien song cua 1 app.
// Cach dung (SC-017): alloc/init (khong lam gi nguy hiem) -> start (co the nem loi)
// -> neu loi thi goi tearDown tren chinh doi tuong do de don phan da tao.
@interface SCAppSlot : NSObject

@property (nonatomic, copy, readonly) NSString *bundleID;
@property (nonatomic, strong, readonly) UIView *containerView;
@property (nonatomic, strong, readonly) id appViewController;
@property (nonatomic, weak) id<SCAppSlotDelegate> delegate;
@property (nonatomic, readonly) BOOL tornDown;
@property (nonatomic, copy, readonly) NSString *deathReason; // ly do o bi huy (de bao tren xe)

@property (nonatomic) BOOL fitMode;     // YES: bao app tu dan trang theo kich thuoc o; NO: keo gian
@property (nonatomic) CGFloat fitScale; // ti le thu nho khi fitMode (mac dinh 0.75)

- (instancetype)initWithBundleIdentifier:(NSString *)bundleID;
- (void)start;                         // co the nem NSException
- (void)layoutInFrame:(CGRect)frame;
- (id)sceneHandle;
// 0.2.5-7.2 (SC-039 B): tra ve ket qua cac buoc THIET YEU (tat Live, dua ve nen, go view).
// SCStepSkipped neu da teardown truoc do. Buoc phu loi chi ghi log.
@property (nonatomic) SCStepStatus teardownResult; // ket qua lan teardown dau tien
- (SCStepStatus)tearDown;              // an toan voi doi tuong dang do; goi nhieu lan khong sao

@end
