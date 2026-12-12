#pragma once
#import <UIKit/UIKit.h>

@class SCAppPicker;

@protocol SCAppPickerDelegate <NSObject>
// bundleID = nil khi bam Huy
- (void)appPicker:(SCAppPicker *)picker didPickBundleID:(NSString *)bundleID;
@end

// Luoi bieu tuong app hien tren man hinh xe de chon app cho 1 ben
@interface SCAppPicker : UIView
@property (nonatomic, readonly) NSInteger side;
@property (nonatomic, weak) id<SCAppPickerDelegate> delegate;
- (instancetype)initWithFrame:(CGRect)frame side:(NSInteger)side;
@end
