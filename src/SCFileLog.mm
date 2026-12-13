// SC-036: ghi log SplitCar ra file van ban de doc bang Filza khi kiem thu tren may that.
//
// Yeu cau (thiet ke da duoc Bo chap thuan, 13/12/2026):
// - Chi chay trong SpringBoard (SCFileLogStart chi duoc goi tu SpringBoard.xm).
// - Thu muc /var/mobile/Library/Logs/SplitCar/, file splitcar-<ngay gio>.log.
// - Toi da 5 file x 2 MB. Xoay vong CHI xoa file "splitcar-*.log"; khong dung toi probe-*.log, .dumped-*.
// - Kiem tra loi mo / ghi / ghi thieu / dong bang ma tra ve cua POSIX (khong chi dua vao @try).
// - Loi bat ky -> tat ghi file cho den het lan chay nay, khong thu lai.
// - Ghi tren hang doi noi tiep rieng, KHONG chan main thread. Hang doi co gioi han (toi da 256 dong
//   cho ghi); vuot thi bo dong va dem lai.
// - Ghi truc tiep bang write(2), khong dem trong process. Khi process crash dot ngot, cac dong con
//   nam trong hang doi (chua ghi) se bi mat.
// - Loc dinh danh: UUID, chuoi hex dai (vi du thu muc preboot cua Dopamine) duoc thay bang <id>.

#import "common.h"
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <sys/utsname.h>
#import <sys/sysctl.h>

#define SC_LOG_DIR          @"/var/mobile/Library/Logs/SplitCar"
#define SC_LOG_PREFIX       @"splitcar-"
#define SC_LOG_SUFFIX       @".log"
#define SC_LOG_MAX_FILES    5
#define SC_LOG_MAX_BYTES    (2 * 1024 * 1024)
#define SC_LOG_MAX_PENDING  256
#define SC_LOG_FORMAT       1

#ifndef SC_COMMIT
#define SC_COMMIT "unknown"
#endif
#ifndef SC_VERSION
#define SC_VERSION "unknown"
#endif

static dispatch_queue_t gQueue = NULL;
static int gFD = -1;                       // chi truy cap tren gQueue
static unsigned long long gBytes = 0;      // chi truy cap tren gQueue
static volatile BOOL gEnabled = NO;        // doc tu moi thread, ghi tren gQueue (hoac luc khoi dong)
static volatile int32_t gPending = 0;
static volatile int32_t gDroppedQueue = 0;
static NSRegularExpression *gRedactUUID = nil, *gRedactHex = nil;

#pragma mark - Loc dinh danh (yeu cau 10)

static NSString *SCRedact(NSString *s)
{
    if (!s.length) return s;
    @try
    {
        NSString *r = [gRedactUUID stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"<id>"];
        r = [gRedactHex stringByReplacingMatchesInString:r options:0 range:NSMakeRange(0, r.length) withTemplate:@"<id>"];
        return r;
    }
    @catch (NSException *e) { return @"(dong log bi bo do loi khi loc dinh danh)"; }
}

#pragma mark - Ghi (chay tren gQueue)

// Tat ghi file vinh vien cho lan chay nay (yeu cau 4)
static void SCFileLogDisable(const char *why, int err)
{
    if (gFD >= 0)
    {
        if (close(gFD) != 0) NSLog(@"[SplitCar] file log: dong file loi (errno %d)", errno);
        gFD = -1;
    }
    gEnabled = NO;
    NSLog(@"[SplitCar] file log: TAT cho lan chay nay (%s, errno %d)", why, err);
}

// Ghi day du buffer, xu ly ghi thieu va EINTR (yeu cau 3). Tra ve NO neu loi.
static BOOL SCWriteAll(const char *buf, size_t len)
{
    size_t done = 0;
    while (done < len)
    {
        ssize_t n = write(gFD, buf + done, len - done);
        if (n < 0)
        {
            if (errno == EINTR) continue;
            SCFileLogDisable("ghi loi", errno);
            return NO;
        }
        if (n == 0)
        {
            SCFileLogDisable("ghi thieu (0 byte)", 0);
            return NO;
        }
        done += (size_t)n;
    }
    return YES;
}

static void SCWriteLineOnQueue(NSString *line)
{
    if (!gEnabled || gFD < 0) return;
    NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    if (!d) return;

    if (gBytes + d.length + 1 > SC_LOG_MAX_BYTES)
    {
        const char *note = "\n(FILE LOG BI CAT: dat gioi han 2 MB; cac dong sau chi con trong log he thong)\n";
        SCWriteAll(note, strlen(note));
        SCFileLogDisable("dat gioi han 2 MB", 0);
        return;
    }
    if (!SCWriteAll((const char *)d.bytes, d.length)) return;
    if (!SCWriteAll("\n", 1)) return;
    gBytes += d.length + 1;
}

#pragma mark - API cho SCLogImpl

static NSString *SCTimestamp(void)
{
    static NSDateFormatter *df;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [NSDateFormatter new];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
        df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    @synchronized (df) { return [df stringFromDate:[NSDate date]]; }
}

void SCFileLogWrite(NSString *msg)
{
    if (!gEnabled || !gQueue || !msg) return;

    // Hang doi co gioi han (yeu cau 5)
    if (__sync_add_and_fetch(&gPending, 1) > SC_LOG_MAX_PENDING)
    {
        __sync_sub_and_fetch(&gPending, 1);
        __sync_add_and_fetch(&gDroppedQueue, 1);
        return;
    }
    NSString *line = [NSString stringWithFormat:@"%@ %@", SCTimestamp(), SCRedact(msg)];
    dispatch_async(gQueue, ^{
        @autoreleasepool
        {
            int32_t dropped = __sync_lock_test_and_set(&gDroppedQueue, 0);
            if (dropped > 0)
                SCWriteLineOnQueue([NSString stringWithFormat:@"%@ [SplitCar] (bo %d dong vi hang doi ghi file day)", SCTimestamp(), dropped]);
            SCWriteLineOnQueue(line);
        }
        __sync_sub_and_fetch(&gPending, 1);
    });
}

#pragma mark - Khoi dong

// Xoay vong: CHI xet file splitcar-*.log, xoa file cu nhat cho toi khi con (MAX - 1) file (yeu cau 2)
static void SCRotate(NSFileManager *fm)
{
    NSError *err = nil;
    NSArray *all = [fm contentsOfDirectoryAtPath:SC_LOG_DIR error:&err];
    if (!all) return;
    NSMutableArray *mine = [NSMutableArray array];
    for (NSString *f in all)
        if ([f hasPrefix:SC_LOG_PREFIX] && [f hasSuffix:SC_LOG_SUFFIX]) [mine addObject:f];
    [mine sortUsingSelector:@selector(compare:)]; // ten co ngay gio -> cu nhat truoc
    while (mine.count > SC_LOG_MAX_FILES - 1)
    {
        NSString *victim = [SC_LOG_DIR stringByAppendingPathComponent:mine.firstObject];
        if (![fm removeItemAtPath:victim error:&err])
            NSLog(@"[SplitCar] file log: khong xoa duoc file cu (%@)", err.localizedDescription);
        [mine removeObjectAtIndex:0];
    }
}

static NSString *SCOSBuild(void)
{
    char buf[64] = {0};
    size_t len = sizeof(buf);
    if (sysctlbyname("kern.osversion", buf, &len, NULL, 0) == 0) return @(buf);
    return @"?";
}

void SCFileLogStart(void)
{
    if (gQueue) return;

    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
    id flag = [prefs objectForKey:kSCFileLog];
    if (flag && ![flag boolValue])
    {
        NSLog(@"[SplitCar] file log: dang tat (fileLog = NO)");
        return;
    }

    gRedactUUID = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}" options:0 error:nil];
    gRedactHex = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Fa-f]{24,}" options:0 error:nil];
    if (!gRedactUUID || !gRedactHex) { NSLog(@"[SplitCar] file log: khong tao duoc bo loc -> tat"); return; }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    if (![fm createDirectoryAtPath:SC_LOG_DIR withIntermediateDirectories:YES attributes:nil error:&err])
    {
        NSLog(@"[SplitCar] file log: khong tao duoc thu muc (%@) -> tat", err.localizedDescription);
        return;
    }
    SCRotate(fm);

    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"yyyyMMdd-HHmmss";
    df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSString *path = [SC_LOG_DIR stringByAppendingPathComponent:[NSString stringWithFormat:@"%@%@%@", SC_LOG_PREFIX, [df stringFromDate:[NSDate date]], SC_LOG_SUFFIX]];

    int fd = open(path.fileSystemRepresentation, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
    if (fd < 0)
    {
        NSLog(@"[SplitCar] file log: khong mo duoc file (errno %d) -> tat", errno);
        return;
    }
    gFD = fd;
    gBytes = 0;
    gQueue = dispatch_queue_create("vn.splitcar.filelog", DISPATCH_QUEUE_SERIAL);
    gEnabled = YES;

    // Header (yeu cau 9, 11): khong co UDID, serial, ten may
    struct utsname u; uname(&u);
    NSString *session = [[NSUUID UUID] UUIDString]; // ngau nhien moi lan chay, khong gan voi thiet bi
    NSString *header = [NSString stringWithFormat:
        @"=== SplitCar file log | dinh dang %d | phien ban %s | commit %s ===\n"
        @"May: %s | iOS %@ (%@) | SpringBoard PID %d | Session %@\n"
        @"safeMode=%d keepAlive=%d rotation=%d placeholder=%d callMinimize=%d\n"
        @"Luu y: dong ghi bat dong bo; neu SpringBoard crash dot ngot co the mat vai dong cuoi.\n",
        SC_LOG_FORMAT, SC_VERSION, SC_COMMIT,
        u.machine, [[UIDevice currentDevice] systemVersion] ?: @"?", SCOSBuild(), getpid(), session,
        SCSafeMode(), SCHookEnabled(kSCHookKeepAlive), SCHookEnabled(kSCHookRotationGuard),
        SCHookEnabled(kSCHookPlaceholder), SCHookEnabled(kSCHookCallMinimize)];
    // Header ghi truc tiep (khong qua bo loc), vi Session ID la UUID ngau nhien moi lan chay,
    // khong phai dinh danh thiet bi; neu qua bo loc no se bi thay bang <id>.
    dispatch_async(gQueue, ^{ SCWriteLineOnQueue(header); });
    NSLog(@"[SplitCar] file log: %@", path);
}
