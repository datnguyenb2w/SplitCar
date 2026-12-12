#import "common.h"
#import "SCAppPicker.h"

static NSString *SCBundleType(id app)
{
    for (id target in @[app, objcInvoke(app, @"info") ?: [NSNull null]])
    {
        if (target != [NSNull null] && [target respondsToSelector:NSSelectorFromString(@"bundleType")])
        {
            id t = objcInvoke(target, @"bundleType");
            if ([t isKindOfClass:[NSString class]]) return t;
        }
    }
    return nil;
}

// Danh sach app co the dua len xe: app nguoi dung + vai app Apple huu ich
static NSArray<NSDictionary *> *SCInstalledApps(void)
{
    NSSet *appleAllowed = [NSSet setWithArray:@[@"com.apple.Maps", @"com.apple.mobilesafari", @"com.apple.Music", @"com.apple.podcasts", @"com.apple.mobileslideshow", @"com.apple.Preferences"]];
    NSMutableArray *list = [NSMutableArray array];
    id controller = objcInvoke(objc_getClass("SBApplicationController"), @"sharedInstance");
    NSArray *apps = nil;
    for (NSString *sel in @[@"allApplications", @"allInstalledApplications"])
    {
        if ([controller respondsToSelector:NSSelectorFromString(sel)]) { apps = objcInvoke(controller, sel); break; }
    }
    for (id app in apps)
    {
        @try
        {
            NSString *bid = objcInvoke(app, @"bundleIdentifier");
            NSString *name = objcInvoke(app, @"displayName");
            if (!bid.length || !name.length) continue;
            BOOL isUser = [SCBundleType(app) isEqualToString:@"User"];
            if (!isUser && ![appleAllowed containsObject:bid]) continue;
            [list addObject:@{@"id": bid, @"name": name}];
        }
        @catch (NSException *e) {}
    }
    [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];
    return list;
}

@interface SCAppPicker ()
@property (nonatomic) NSInteger side;
@property (nonatomic, strong) NSArray<NSDictionary *> *apps;
@end

@implementation SCAppPicker

- (instancetype)initWithFrame:(CGRect)frame side:(NSInteger)side
{
    if ((self = [super initWithFrame:frame]))
    {
        _side = side;
        self.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.96];
        self.layer.cornerRadius = 10;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 8, frame.size.width - 120, 36)];
        title.text = (side == 0) ? @"Chọn ứng dụng — bên trái" : @"Chọn ứng dụng — bên phải";
        title.textColor = [UIColor whiteColor];
        title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
        [self addSubview:title];

        UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
        cancel.frame = CGRectMake(frame.size.width - 96, 8, 84, 36);
        [cancel setTitle:@"Huỷ" forState:UIControlStateNormal];
        cancel.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        cancel.tintColor = [UIColor whiteColor];
        [cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:cancel];

        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 50, frame.size.width, frame.size.height - 50)];
        [self addSubview:scroll];

        self.apps = SCInstalledApps();
        CGFloat cell = 92, iconSize = 54;
        NSInteger cols = MAX(1, (NSInteger)(frame.size.width / cell));
        CGFloat inset = (frame.size.width - cols * cell) / 2;
        for (NSUInteger i = 0; i < self.apps.count; i++)
        {
            NSDictionary *app = self.apps[i];
            CGFloat x = inset + (i % cols) * cell, y = (i / cols) * (cell + 8);

            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(x, y, cell, cell + 8);
            b.tag = i;
            [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];

            UIImage *icon = ((id (*)(id, SEL, id, int, CGFloat))objc_msgSend)(objc_getClass("UIImage"), NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:"), app[@"id"], 2, [UIScreen mainScreen].scale);
            UIImageView *iv = [[UIImageView alloc] initWithImage:icon];
            iv.frame = CGRectMake((cell - iconSize) / 2, 6, iconSize, iconSize);
            iv.userInteractionEnabled = NO;
            [b addSubview:iv];

            UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(2, 6 + iconSize + 4, cell - 4, 30)];
            name.text = app[@"name"];
            name.textColor = [UIColor whiteColor];
            name.font = [UIFont systemFontOfSize:12];
            name.textAlignment = NSTextAlignmentCenter;
            name.numberOfLines = 2;
            name.userInteractionEnabled = NO;
            [b addSubview:name];

            [scroll addSubview:b];
        }
        NSInteger rows = (self.apps.count + cols - 1) / cols;
        scroll.contentSize = CGSizeMake(frame.size.width, rows * (cell + 8) + 10);
    }
    return self;
}

- (void)tapped:(UIButton *)sender
{
    NSString *bid = self.apps[sender.tag][@"id"];
    [self.delegate appPicker:self didPickBundleID:bid];
}

- (void)cancel
{
    [self.delegate appPicker:self didPickBundleID:nil];
}

@end
