// SplitCar Probe 0.3.0~probe2: THU DONG HOAN TOAN
// Muc dich: doc thong tin class/method cua DashBoard (giao dien CarPlay) tren iOS 16.7.10
// de chuan bi SplitCar cach B.
//
// Nguyen tac (theo review SC-009, SC-010, SC-013):
// - KHONG hook bat ky ham nao, khong goi ham nao cua DashBoard. Chi doc metadata Objective-C runtime.
// - Moi thao tac ghi log nam trong @try: loi ghi log chi lam mat log, khong anh huong CarPlay.
// - Dump day du chi 1 lan cho moi phien ban iOS (file moc). Cac lan sau chi ghi vai dong.
// - Giu toi da 3 file log, moi file toi da 8 MB. Khong ghi URL, vi tri hay du lieu ca nhan.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <sys/utsname.h>
#import <sys/sysctl.h>

#define PROBE_VERSION @"0.3.0~probe2"
#define MAX_LOG_FILES 3
#define MAX_LOG_BYTES (8ull * 1024 * 1024)

static NSFileHandle *gLog = nil;
static NSString *gLogDir = nil;
static NSString *gLogPath = nil;
static NSString *gProc = nil;
static unsigned long long gBytes = 0;
static BOOL gTruncated = NO;

#pragma mark - Log an toan (fail-open)

static void PWrite(NSString *msg)
{
    @try
    {
        @synchronized ([NSFileHandle class])
        {
            if (!gLog || gTruncated) return;
            NSData *d = [[msg stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
            if (gBytes + d.length > MAX_LOG_BYTES)
            {
                gTruncated = YES;
                [gLog writeData:[@"\n(LOG BI CAT: dat gioi han 8 MB)\n" dataUsingEncoding:NSUTF8StringEncoding]];
                return;
            }
            [gLog writeData:d];
            gBytes += d.length;
        }
    }
    @catch (NSException *e)
    {
        gLog = nil; // het dung luong / mat quyen ghi -> tat log, khong lam gi them
    }
}

static void PLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
static void PLog(NSString *fmt, ...)
{
    @try
    {
        va_list ap;
        va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        PWrite(msg);
    }
    @catch (NSException *e) {}
}

static void PLogImportant(NSString *msg)
{
    @try { NSLog(@"[SplitCarProbe] %@", msg); } @catch (NSException *e) {}
    PWrite(msg);
}

static NSString *OSBuild(void)
{
    char buf[64] = {0};
    size_t len = sizeof(buf);
    if (sysctlbyname("kern.osversion", buf, &len, NULL, 0) == 0) return @(buf);
    return @"?";
}

// Xoa bot file cu de chi con toi da (MAX_LOG_FILES - 1) file truoc khi tao file moi
static void RotateLogs(NSString *dir)
{
    @try
    {
        NSArray *all = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
        NSMutableArray *logs = [NSMutableArray array];
        for (NSString *f in all)
            if ([f hasPrefix:@"probe-"] && [f hasSuffix:@".log"]) [logs addObject:f];
        [logs sortUsingSelector:@selector(compare:)]; // ten co ngay gio -> cu nhat dung truoc
        while (logs.count > MAX_LOG_FILES - 1)
        {
            [[NSFileManager defaultManager] removeItemAtPath:[dir stringByAppendingPathComponent:logs.firstObject] error:nil];
            [logs removeObjectAtIndex:0];
        }
    }
    @catch (NSException *e) {}
}

static void OpenLog(void)
{
    @try
    {
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        NSString *name = [NSString stringWithFormat:@"probe-%@-%@.log", [df stringFromDate:[NSDate date]], gProc];
        NSArray *dirs = @[@"/var/mobile/Library/Logs/SplitCar", @"/var/tmp/SplitCar", [NSTemporaryDirectory() stringByAppendingPathComponent:@"SplitCar"]];
        for (NSString *dir in dirs)
        {
            [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            RotateLogs(dir);
            NSString *path = [dir stringByAppendingPathComponent:name];
            if ([[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil])
            {
                gLog = [NSFileHandle fileHandleForWritingAtPath:path];
                if (gLog) { gLogPath = path; gLogDir = dir; break; }
            }
        }
    }
    @catch (NSException *e) { gLog = nil; }
    @try { NSLog(@"[SplitCarProbe] %@: file log = %@", gProc, gLogPath ?: @"(khong mo duoc file)"); } @catch (NSException *e) {}
}

#pragma mark - Doc metadata (thu dong)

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
    for (NSString *l in lines) PWrite(l);
}

static void DumpClass(Class cls)
{
    @try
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
    @catch (NSException *e) { PLog(@"  (loi khi doc class %s)", class_getName(cls)); }
}

static void DumpImage(NSString *path, NSString *label, BOOL full)
{
    @try
    {
        if (!path) { PLogImportant([NSString stringWithFormat:@"### %@: khong tim thay image", label]); return; }
        unsigned int count = 0;
        const char **names = objc_copyClassNamesForImage(path.UTF8String, &count);
        NSMutableArray *sorted = [NSMutableArray array];
        for (unsigned int i = 0; i < count; i++) [sorted addObject:@(names[i])];
        free(names);
        [sorted sortUsingSelector:@selector(compare:)];
        PLogImportant([NSString stringWithFormat:@"### %@: %@ (%u class)", label, path, count]);
        if (!full) return;
        PLog(@"Danh sach class: %@", [sorted componentsJoinedByString:@", "]);
        for (NSString *n in sorted)
        {
            if (gTruncated || !gLog) break;
            Class c = objc_getClass(n.UTF8String);
            if (c) DumpClass(c);
        }
    }
    @catch (NSException *e) { PLog(@"(loi khi dump %@)", label); }
}

static void ListImages(void)
{
    @try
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
    @catch (NSException *e) {}
}

// Liet ke ten method co tu khoa trong cac class DB* (chi doc ten, khong goi)
static void FindSelectors(NSArray<NSString *> *keywords)
{
    @try
    {
        PLog(@"\n### Method chua tu khoa %@ (trong cac class DB*):", [keywords componentsJoinedByString:@", "]);
        int numClasses = objc_getClassList(NULL, 0);
        if (numClasses <= 0) return;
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
                NSString *low = sel.lowercaseString;
                for (NSString *k in keywords)
                    if ([low containsString:k]) { PLog(@"  -[%s %@] [%s]", cn, sel, method_getTypeEncoding(ms[j])); break; }
            }
            free(ms);
        }
        free(classes);
    }
    @catch (NSException *e) {}
}

#pragma mark - Khoi dong

%ctor
{
    @autoreleasepool
    {
        @try
        {
            NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"?";
            gProc = [[[NSProcessInfo processInfo] processName] copy] ?: bid;
            OpenLog();
            if (!gLog) return;

            struct utsname u; uname(&u);
            NSString *ios = [[UIDevice currentDevice] systemVersion] ?: @"?";
            NSString *build = OSBuild();
            PLogImportant([NSString stringWithFormat:@"=== SplitCar Probe %@ (thu dong) trong %@ (bundle %@) ===", PROBE_VERSION, gProc, bid]);
            PLog(@"May: %s, iOS %@ (%@)", u.machine, ios, build);

            BOOL isCarPlay = [gProc isEqualToString:@"CarPlay"] || [bid isEqualToString:@"com.apple.CarPlayApp"];

            // File moc: da dump day du cho phien ban iOS nay chua?
            NSString *marker = [gLogDir stringByAppendingPathComponent:[NSString stringWithFormat:@".dumped-%@-%@-%@", PROBE_VERSION, build, gProc]];
            BOOL full = ![[NSFileManager defaultManager] fileExistsAtPath:marker];
            PLog(@"Che do: %@", full ? @"DUMP DAY DU (lan dau tren phien ban iOS nay)" : @"GON (da dump truoc do; xoa file .dumped-* de dump lai)");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                @autoreleasepool
                {
                    @try
                    {
                        ListImages();
                        NSString *dash = ImagePathForClassNamed("DBDashboard") ?: ImagePathForClassNamed("DBEnvironmentConfiguration");
                        if (isCarPlay)
                        {
                            DumpImage(dash, @"DashBoard", full);
                            if (full) FindSelectors(@[@"split", @"layout", @"sceneframe", @"safearea", @"present", @"launch", @"background", @"deactivate", @"handleevent", @"dock", @"sidebar", @"focus"]);
                        }
                        DumpImage([[NSBundle mainBundle] executablePath], @"File chay chinh", full);

                        if (full && !gTruncated && gLog)
                            [[NSFileManager defaultManager] createFileAtPath:marker contents:[NSData data] attributes:nil];

                        PLogImportant(full ? @"=== Dump xong. Gui file log nay cho Claude. ===" : @"=== Xong (che do gon). ===");
                        @synchronized ([NSFileHandle class]) { [gLog closeFile]; gLog = nil; }
                    }
                    @catch (NSException *e) {}
                }
            });
        }
        @catch (NSException *e) {}
    }
}
