// SplitCar Probe 0.3.0~probe1
// Muc dich: tham do DashBoard (giao dien CarPlay) tren iOS 16.7.10 de chuan bi SplitCar cach B.
// CHI GHI LOG. Moi hook quan sat deu goi ham goc ngay va khong doi gia tri tra ve.
// Chi hook khi type encoding dung nhu mong doi, sai thi bo qua.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <sys/utsname.h>
#import <substrate.h>

static NSFileHandle *gLog = nil;
static NSString *gLogPath = nil;
static NSString *gProc = nil;

static void PLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
static void PLog(NSString *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    @synchronized ([NSFileHandle class])
    {
        if (gLog)
        {
            [gLog writeData:[[msg stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
        }
    }
}

static void PLogImportant(NSString *msg)
{
    NSLog(@"[SplitCarProbe] %@", msg);
    PLog(@"%@", msg);
}

static void OpenLog(void)
{
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *name = [NSString stringWithFormat:@"probe-%@-%@.log", gProc, [df stringFromDate:[NSDate date]]];
    NSArray *dirs = @[@"/var/mobile/Library/Logs/SplitCar", @"/var/tmp/SplitCar", [NSTemporaryDirectory() stringByAppendingPathComponent:@"SplitCar"]];
    for (NSString *dir in dirs)
    {
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *path = [dir stringByAppendingPathComponent:name];
        if ([[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil])
        {
            gLog = [NSFileHandle fileHandleForWritingAtPath:path];
            if (gLog) { gLogPath = path; break; }
        }
    }
    NSLog(@"[SplitCarProbe] %@: file log = %@", gProc, gLogPath ?: @"(KHONG MO DUOC FILE, chi co NSLog)");
}

#pragma mark - Dump runtime

static NSString *ImagePathForClassNamed(const char *name)
{
    Class c = objc_getClass(name);
    if (!c) return nil;
    Dl_info info;
    if (dladdr((__bridge void *)c, &info) && info.dli_fname) return @(info.dli_fname);
    return nil;
}

static void DumpMethods(Class cls, BOOL meta)
{
    unsigned int n = 0;
    Method *list = class_copyMethodList(meta ? object_getClass(cls) : cls, &n);
    NSMutableArray *lines = [NSMutableArray array];
    for (unsigned int i = 0; i < n; i++)
    {
        const char *enc = method_getTypeEncoding(list[i]);
        [lines addObject:[NSString stringWithFormat:@"  %c %@  [%s]", meta ? '+' : '-', NSStringFromSelector(method_getName(list[i])), enc ?: "?"]];
    }
    free(list);
    [lines sortUsingSelector:@selector(compare:)];
    for (NSString *l in lines) PLog(@"%@", l);
}

static void DumpClass(Class cls)
{
    NSMutableString *chain = [NSMutableString string];
    for (Class s = class_getSuperclass(cls); s; s = class_getSuperclass(s)) [chain appendFormat:@" : %s", class_getName(s)];

    unsigned int np = 0;
    Protocol * __unsafe_unretained *protos = class_copyProtocolList(cls, &np);
    NSMutableArray *pn = [NSMutableArray array];
    for (unsigned int i = 0; i < np; i++) [pn addObject:@(protocol_getName(protos[i]))];
    free(protos);

    PLog(@"\n@interface %s%@%@", class_getName(cls), chain, pn.count ? [NSString stringWithFormat:@" <%@>", [pn componentsJoinedByString:@", "]] : @"");

    unsigned int ni = 0;
    Ivar *ivars = class_copyIvarList(cls, &ni);
    for (unsigned int i = 0; i < ni; i++)
        PLog(@"  ivar %s [%s]", ivar_getName(ivars[i]) ?: "?", ivar_getTypeEncoding(ivars[i]) ?: "?");
    free(ivars);

    unsigned int nprop = 0;
    objc_property_t *props = class_copyPropertyList(cls, &nprop);
    for (unsigned int i = 0; i < nprop; i++)
        PLog(@"  @property %s [%s]", property_getName(props[i]), property_getAttributes(props[i]) ?: "?");
    free(props);

    DumpMethods(cls, YES);
    DumpMethods(cls, NO);
}

static void DumpImage(NSString *path, NSString *label)
{
    if (!path) { PLogImportant([NSString stringWithFormat:@"### %@: khong tim thay image", label]); return; }
    unsigned int count = 0;
    const char **names = objc_copyClassNamesForImage(path.UTF8String, &count);
    PLogImportant([NSString stringWithFormat:@"### %@: %@ (%u class)", label, path, count]);
    NSMutableArray *sorted = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) [sorted addObject:@(names[i])];
    free(names);
    [sorted sortUsingSelector:@selector(compare:)];
    PLog(@"Danh sach class: %@", [sorted componentsJoinedByString:@", "]);
    for (NSString *n in sorted)
    {
        Class c = objc_getClass(n.UTF8String);
        if (c) DumpClass(c);
    }
}

static void ListImages(void)
{
    PLog(@"\n### Thu vien da nap lien quan CarPlay / DashBoard / tweak:");
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++)
    {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        NSString *s = @(name);
        NSString *l = s.lowercaseString;
        if ([l containsString:@"carplay"] || [l containsString:@"dashboard"] || [l containsString:@"carkit"] ||
            [l containsString:@"/var/jb"] || [l containsString:@"substrate"] || [l containsString:@"ellekit"] ||
            [l containsString:@"carbridge"] || [l containsString:@"sideplay"])
            PLog(@"  %@", s);
    }
}

#pragma mark - Hook quan sat (goi ham goc ngay, khong doi ket qua)

static BOOL EncodingIs(Method m, const char *ret, int objArgs)
{
    if (!m) return NO;
    char r[256] = {0};
    method_getReturnType(m, r, sizeof(r));
    if (strncmp(r, ret, strlen(ret)) != 0) return NO;
    if ((int)method_getNumberOfArguments(m) != 2 + objArgs) return NO;
    for (int i = 0; i < objArgs; i++)
    {
        char a[64] = {0};
        method_getArgumentType(m, 2 + i, a, sizeof(a));
        if (a[0] != '@') return NO;
    }
    return YES;
}

static NSString *Describe(id obj)
{
    if (!obj) return @"nil";
    NSMutableString *s = [NSMutableString stringWithFormat:@"<%s %p", object_getClassName(obj), (__bridge void *)obj];
    for (NSString *k in @[@"bundleIdentifier", @"identifier", @"displayName", @"type", @"eventType", @"application", @"applicationInfo", @"context"])
    {
        if ([obj respondsToSelector:NSSelectorFromString(k)])
        {
            @try
            {
                id v = [obj valueForKey:k];
                if (v) [s appendFormat:@" %@=%@", k, [v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]] ? v : [NSString stringWithFormat:@"<%s>", object_getClassName(v)]];
            }
            @catch (NSException *e) {}
        }
    }
    [s appendString:@">"];
    return s;
}

static int gCallBudget = 400; // tranh log qua lon

// -[DBDashboard handleEvent:] (void)
static void (*orig_handleEvent_v)(id, SEL, id);
static void hook_handleEvent_v(id self, SEL _cmd, id event)
{
    if (gCallBudget-- > 0) PLog(@"[call] -[DBDashboard handleEvent:] %@ ctx=%@", Describe(event), [event respondsToSelector:NSSelectorFromString(@"context")] ? Describe([event valueForKey:@"context"]) : @"-");
    orig_handleEvent_v(self, _cmd, event);
}
// -[DBDashboard handleEvent:] (BOOL)
static BOOL (*orig_handleEvent_b)(id, SEL, id);
static BOOL hook_handleEvent_b(id self, SEL _cmd, id event)
{
    BOOL r = orig_handleEvent_b(self, _cmd, event);
    if (gCallBudget-- > 0) PLog(@"[call] -[DBDashboard handleEvent:] %@ ctx=%@ -> %d", Describe(event), [event respondsToSelector:NSSelectorFromString(@"context")] ? Describe([event valueForKey:@"context"]) : @"-", r);
    return r;
}

// -[DBDashboard sceneFrameForAppInfo:proxyAppInfo:] (CGRect)
static CGRect (*orig_sceneFrame)(id, SEL, id, id);
static CGRect hook_sceneFrame(id self, SEL _cmd, id app, id proxy)
{
    CGRect r = orig_sceneFrame(self, _cmd, app, proxy);
    if (gCallBudget-- > 0) PLog(@"[call] sceneFrameForAppInfo: %@ proxy=%@ -> %@", Describe(app), Describe(proxy), NSStringFromCGRect(r));
    return r;
}

// -[DBDashboard _launchAppWithInfo:forURL:] (void)
static void (*orig_launch)(id, SEL, id, id);
static void hook_launch(id self, SEL _cmd, id info, id url)
{
    if (gCallBudget-- > 0) PLog(@"[call] _launchAppWithInfo: %@ url=%@", Describe(info), url);
    orig_launch(self, _cmd, info, url);
}

static void TryHook(const char *cls, NSString *selName, const char *ret, int objArgs, IMP hook, IMP *orig)
{
    Class c = objc_getClass(cls);
    Method m = c ? class_getInstanceMethod(c, NSSelectorFromString(selName)) : NULL;
    if (!m) { PLogImportant([NSString stringWithFormat:@"[hook] BO QUA %s %@: khong co", cls, selName]); return; }
    if (!EncodingIs(m, ret, objArgs))
    {
        PLogImportant([NSString stringWithFormat:@"[hook] BO QUA %s %@: encoding %s khong khop", cls, selName, method_getTypeEncoding(m)]);
        return;
    }
    MSHookMessageEx(c, NSSelectorFromString(selName), hook, orig);
    PLogImportant([NSString stringWithFormat:@"[hook] quan sat %s %@ [%s]", cls, selName, method_getTypeEncoding(m)]);
}

static void InstallObservers(void)
{
    Class d = objc_getClass("DBDashboard");
    Method he = d ? class_getInstanceMethod(d, NSSelectorFromString(@"handleEvent:")) : NULL;
    if (EncodingIs(he, "v", 1)) TryHook("DBDashboard", @"handleEvent:", "v", 1, (IMP)hook_handleEvent_v, (IMP *)&orig_handleEvent_v);
    else if (EncodingIs(he, "B", 1)) TryHook("DBDashboard", @"handleEvent:", "B", 1, (IMP)hook_handleEvent_b, (IMP *)&orig_handleEvent_b);
    else PLogImportant([NSString stringWithFormat:@"[hook] BO QUA DBDashboard handleEvent: encoding %s", he ? method_getTypeEncoding(he) : "(khong co)"]);

    TryHook("DBDashboard", @"sceneFrameForAppInfo:proxyAppInfo:", "{CGRect", 2, (IMP)hook_sceneFrame, (IMP *)&orig_sceneFrame);
    TryHook("DBDashboard", @"_launchAppWithInfo:forURL:", "v", 2, (IMP)hook_launch, (IMP *)&orig_launch);
}

// Liet ke ten method co chua tu khoa (chi ghi ten, khong hook)
static void FindSelectors(NSArray<NSString *> *keywords)
{
    PLog(@"\n### Method chua tu khoa %@ (trong cac class DB*):", keywords);
    int numClasses = objc_getClassList(NULL, 0);
    Class *classes = (Class *)malloc(sizeof(Class) * numClasses);
    numClasses = objc_getClassList(classes, numClasses);
    for (int i = 0; i < numClasses; i++)
    {
        const char *cn = class_getName(classes[i]);
        if (strncmp(cn, "DB", 2) != 0) continue;
        unsigned int n = 0;
        Method *ms = class_copyMethodList(classes[i], &n);
        for (unsigned int j = 0; j < n; j++)
        {
            NSString *sel = NSStringFromSelector(method_getName(ms[j]));
            for (NSString *k in keywords)
                if ([sel.lowercaseString containsString:k.lowercaseString]) { PLog(@"  -[%s %@] [%s]", cn, sel, method_getTypeEncoding(ms[j])); break; }
        }
        free(ms);
    }
    free(classes);
}

#pragma mark - Khoi dong

%ctor
{
    @autoreleasepool
    {
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"?";
        gProc = [[[NSProcessInfo processInfo] processName] copy] ?: bid;
        OpenLog();

        struct utsname u; uname(&u);
        PLogImportant([NSString stringWithFormat:@"=== SplitCar Probe 0.3.0~probe1 trong %@ (bundle %@, pid %d) ===", gProc, bid, getpid()]);
        PLog(@"May: %s, iOS %@, duong dan: %@", u.machine, [[UIDevice currentDevice] systemVersion], [[NSBundle mainBundle] bundlePath]);
        PLog(@"File log: %@", gLogPath);

        BOOL isCarPlay = [gProc isEqualToString:@"CarPlay"] || [bid isEqualToString:@"com.apple.CarPlayApp"];
        if (isCarPlay) InstallObservers();

        // Dump sau 5 giay de chac chan framework da nap xong
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @autoreleasepool
            {
                ListImages();
                NSString *dash = ImagePathForClassNamed("DBDashboard") ?: ImagePathForClassNamed("DBEnvironmentConfiguration");
                if (isCarPlay)
                {
                    DumpImage(dash, @"DashBoard");
                    FindSelectors(@[@"split", @"layout", @"sceneFrame", @"safeArea", @"present", @"launch", @"background", @"deactivate", @"handleEvent", @"dock", @"sidebar", @"focus"]);
                }
                DumpImage([[NSBundle mainBundle] executablePath], @"File chay chinh");
                PLogImportant(@"=== Dump xong. Giu CarPlay ket noi, mo vai app (VietMap, YouTube qua CarBridge, Nhac...) roi gui file log nay. ===");
            }
        });
    }
}
