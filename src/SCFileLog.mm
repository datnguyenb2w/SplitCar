// SC-036: ghi log SplitCar ra file van ban de doc bang Filza khi kiem thu tren may that.
//
// Yeu cau (thiet ke Bo chap thuan 13/12/2026, sua theo ra soat 0.2.5-4):
// - Chi chay trong SpringBoard (SCFileLogStart chi goi tu SpringBoard.xm).
// - /var/mobile/Library/Logs/SplitCar/splitcar-<ngay gio>-<pid>[-n].log, ten DUY NHAT moi phien (SC-036.1).
// - Toi da 5 file x 2 MB, ke ca dong thong bao cat (SC-036.2). Xoay vong CHI xoa "splitcar-*.log".
//   Neu khong xoa duoc file cu de giu tong <= 5 file thi KHONG tao file moi (SC-036.2).
// - Tao thu muc, xoay vong, mo file deu chay tren hang doi rieng; SpringBoard khoi dong khong cho
//   thao tac file nao (SC-036.3).
// - Trang thai dung chung giua cac thread dung C11 atomics (SC-036.4); fd va so byte chi truy cap
//   tren hang doi noi tiep.
// - Kiem tra loi mo/ghi/ghi thieu/dong bang ma tra ve POSIX. Loi -> tat ghi file cho het lan chay.
// - Hang doi toi da 256 dong cho ghi; vuot thi bo va dem lai.
// - Ghi thang bang write(2). Crash dot ngot co the mat cac dong con trong hang doi.
// - Loc UUID va chuoi hex dai. Day KHONG phai co che an danh toan dien (SC-036.6).

#import "common.h"
#import "SCRedact.h"
#import "SCDiagCore.h"
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <stdatomic.h>
#import <sys/utsname.h>
#import <sys/sysctl.h>

#define SC_LOG_DIR          @"/var/mobile/Library/Logs/SplitCar"
#define SC_LOG_PREFIX       @"splitcar-"
#define SC_LOG_SUFFIX       @".log"
#define SC_LOG_MAX_FILES    5
#define SC_LOG_MAX_BYTES    (2 * 1024 * 1024)
#define SC_LOG_NOTE_RESERVE 256          // cho danh cho dong thong bao cat, nam TRONG gioi han 2 MB
#define SC_LOG_MAX_PENDING  256
#define SC_LOG_FORMAT       2

#ifndef SC_COMMIT
#define SC_COMMIT "unknown"
#endif
#ifndef SC_VERSION
#define SC_VERSION "unknown"
#endif

// --- Trang thai dung chung giua cac thread (SC-036.4)
static atomic_bool gAccepting = false;     // nhan dong moi vao hang doi
static atomic_int gPending = 0;
static atomic_int gDroppedQueue = 0;
static dispatch_queue_t gQueue = NULL;     // gan MOT lan, truoc khi gAccepting = true (release/acquire)

// --- Chi truy cap tren gQueue
static int gFD = -1;
static unsigned long long gBytes = 0;
static BOOL gDisabled = NO;

#pragma mark - Loc dinh danh (gioi han: khong phai an danh toan dien)

// 0.2.5-7.2: dung bo loc chung trong SCRedact.mm (cung hai mau, cung cach thay).
static NSString *SCRedact(NSString *s) { return SCRedactString(s); }

#pragma mark - Ghi (chi chay tren gQueue)

static void SCFileLogDisable(const char *why, int err)
{
    atomic_store(&gAccepting, false);
    gDisabled = YES;
    if (gFD >= 0)
    {
        if (close(gFD) != 0) NSLog(@"[SplitCar] file log: dong file loi (errno %d)", errno);
        gFD = -1;
    }
    NSLog(@"[SplitCar] file log: TAT cho lan chay nay (%s, errno %d)", why, err);
}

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
        if (n == 0) { SCFileLogDisable("ghi thieu (0 byte)", 0); return NO; }
        done += (size_t)n;
    }
    return YES;
}

static void SCWriteLineOnQueue(NSString *line)
{
    if (gDisabled || gFD < 0) return;
    NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    if (!d) return;

    // SC-036.2: luon chua cho cho dong thong bao cat, de tong file khong vuot 2 MB
    if (gBytes + d.length + 1 > SC_LOG_MAX_BYTES - SC_LOG_NOTE_RESERVE)
    {
        const char *note = "\n(FILE LOG BI CAT: dat gioi han 2 MB; cac dong sau chi con trong log he thong)\n";
        if (gBytes + strlen(note) <= SC_LOG_MAX_BYTES) SCWriteAll(note, strlen(note));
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
    if (!msg || !atomic_load_explicit(&gAccepting, memory_order_acquire)) return;
    dispatch_queue_t q = gQueue; // da gan truoc khi gAccepting = true

    if (atomic_fetch_add(&gPending, 1) >= SC_LOG_MAX_PENDING)
    {
        atomic_fetch_sub(&gPending, 1);
        atomic_fetch_add(&gDroppedQueue, 1);
        return;
    }
    NSString *stamp = SCTimestamp();
    dispatch_async(q, ^{
        @autoreleasepool
        {
            int dropped = atomic_exchange(&gDroppedQueue, 0);
            if (dropped > 0)
                SCWriteLineOnQueue([NSString stringWithFormat:@"%@ [SplitCar] (bo %d dong vi hang doi ghi file day)", SCTimestamp(), dropped]);
            // Loc dinh danh tren hang doi (khong ton thoi gian cua thread goi)
            SCWriteLineOnQueue([NSString stringWithFormat:@"%@ %@", stamp, SCRedact(msg)]);
        }
        atomic_fetch_sub(&gPending, 1);
    });
}

#pragma mark - NV-02: duong ghi RIENG cho log chan doan [diag]
// Mo rong pham vi duoc anh Dat duyet 14/12/2026 (PR #5). Duong ghi log an toan o tren KHONG doi:
// - hang doi rieng gDiagPending (toi da 32), khong dung gPending (256) cua log an toan;
// - ngan sach byte rieng gDiagBytes (64 KB / file), KHONG cong vao gBytes nen khong lam giam 2 MB
//   cua log an toan. File co the dai them toi da 64 KB khi bat chan doan;
// - cung hang doi noi tiep de giu thu tu dong trong file; ngung khi file log da tat (gDisabled).
static atomic_int gDiagPending = 0;
static atomic_int gDiagDroppedQueue = 0;
static unsigned long long gDiagBytes = 0; // chi tren gQueue
static int gDiagCapped = 0;               // chi tren gQueue

static void SCWriteDiagLineOnQueue(NSString *line)
{
    if (gDisabled || gFD < 0 || !line) return;
    NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    if (!d) return;
    switch (SCDiagFileAdmit(gDiagBytes, gDiagCapped, (unsigned long long)d.length + 1))
    {
        case SCDiagFileDrop: return;
        case SCDiagFileCapNote: {
            const char *note = "(CHAN DOAN: dat gioi han 64 KB rieng cua [diag] trong file nay; cac dong [diag] sau chi con trong log he thong)\n";
            gDiagCapped = 1;
            if (SCWriteAll(note, strlen(note))) gDiagBytes += strlen(note);
            return;
        }
        case SCDiagFileWrite: break;
    }
    if (!SCWriteAll((const char *)d.bytes, d.length)) return;
    if (!SCWriteAll("\n", 1)) return;
    gDiagBytes += d.length + 1;
}

// Tra ve YES neu dong da duoc XEP vao hang doi ghi file (chua phai da co trong file).
BOOL SCFileLogWriteDiag(NSString *msg)
{
    if (!msg || !atomic_load_explicit(&gAccepting, memory_order_acquire)) return NO;
    dispatch_queue_t q = gQueue;
    if (atomic_fetch_add(&gDiagPending, 1) >= SC_DIAG_FILE_MAX_PENDING)
    {
        atomic_fetch_sub(&gDiagPending, 1);
        atomic_fetch_add(&gDiagDroppedQueue, 1);
        return NO;
    }
    NSString *stamp = SCTimestamp();
    dispatch_async(q, ^{
        @autoreleasepool
        {
            int dropped = atomic_exchange(&gDiagDroppedQueue, 0);
            if (dropped > 0)
                SCWriteDiagLineOnQueue([NSString stringWithFormat:@"%@ [SplitCar] [diag] (bo %d dong [diag] vi hang doi rieng day)", SCTimestamp(), dropped]);
            SCWriteDiagLineOnQueue([NSString stringWithFormat:@"%@ %@", stamp, msg]); // msg da qua bo loc SC-036 o SCDiag.mm
        }
        atomic_fetch_sub(&gDiagPending, 1);
    });
    return YES;
}

#pragma mark - Mo file (chay tren gQueue - SC-036.3)

// Tra ve NO neu khong dua duoc so file splitcar-*.log ve <= (MAX - 1)
static BOOL SCRotate(NSFileManager *fm)
{
    NSError *err = nil;
    NSArray *all = [fm contentsOfDirectoryAtPath:SC_LOG_DIR error:&err];
    if (!all) { NSLog(@"[SplitCar] file log: khong doc duoc thu muc (%@)", err.localizedDescription); return NO; }
    NSMutableArray *mine = [NSMutableArray array];
    for (NSString *f in all)
        if ([f hasPrefix:SC_LOG_PREFIX] && [f hasSuffix:SC_LOG_SUFFIX]) [mine addObject:f];
    [mine sortUsingSelector:@selector(compare:)]; // ten co ngay gio -> cu nhat truoc
    while (mine.count > SC_LOG_MAX_FILES - 1)
    {
        NSString *victim = [SC_LOG_DIR stringByAppendingPathComponent:mine.firstObject];
        if (![fm removeItemAtPath:victim error:&err])
        {
            NSLog(@"[SplitCar] file log: khong xoa duoc file cu (%@)", err.localizedDescription);
            return NO; // SC-036.2: khong tao them file khi chua giu duoc gioi han
        }
        [mine removeObjectAtIndex:0];
    }
    return YES;
}

static NSString *SCOSBuild(void)
{
    char buf[64] = {0};
    size_t len = sizeof(buf);
    if (sysctlbyname("kern.osversion", buf, &len, NULL, 0) == 0) return @(buf);
    return @"?";
}

static void SCOpenOnQueue(NSString *header)
{
    @try
    {
        if (!SCRedactReady()) { SCFileLogDisable("khong tao duoc bo loc", 0); return; }

        NSFileManager *fm = [NSFileManager defaultManager];
        NSError *err = nil;
        if (![fm createDirectoryAtPath:SC_LOG_DIR withIntermediateDirectories:YES attributes:nil error:&err])
        { SCFileLogDisable("khong tao duoc thu muc", 0); return; }
        if (!SCRotate(fm)) { SCFileLogDisable("khong giu duoc gioi han 5 file", 0); return; }

        // SC-036.1: ten duy nhat = ngay gio + PID; O_EXCL, neu trung thi them hau to -1, -2...
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        NSString *base = [NSString stringWithFormat:@"%@%@-%d", SC_LOG_PREFIX, [df stringFromDate:[NSDate date]], getpid()];
        int fd = -1, lastErr = 0;
        NSString *path = nil;
        for (int n = 0; n < 10 && fd < 0; n++)
        {
            path = [SC_LOG_DIR stringByAppendingPathComponent:[NSString stringWithFormat:@"%@%@%@", base, n ? [NSString stringWithFormat:@"-%d", n] : @"", SC_LOG_SUFFIX]];
            fd = open(path.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0644);
            if (fd < 0) { lastErr = errno; if (lastErr != EEXIST) break; }
        }
        if (fd < 0) { SCFileLogDisable("khong mo duoc file", lastErr); return; }
        gFD = fd;
        gBytes = 0;
        SCWriteLineOnQueue(header);
        NSLog(@"[SplitCar] file log: %@", path);
    }
    @catch (NSException *e) { SCFileLogDisable("ngoai le khi khoi tao", 0); }
}

#pragma mark - Khoi dong: chi tao hang doi va gui viec mo file; khong thao tac file tren main thread

void SCFileLogStart(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:SC_PREFS_SUITE];
        id flag = [prefs objectForKey:kSCFileLog];
        if (flag && ![flag boolValue]) { NSLog(@"[SplitCar] file log: dang tat (fileLog = NO)"); return; }

        // Header khong qua bo loc: chi gom gia tri co kiem soat. safeMode o day la trang thai BAN DAU
        // (truoc kiem tra crash); trang thai SAU kiem tra do SpringBoard.xm ghi rieng (SC-036.5).
        struct utsname u; uname(&u);
        NSString *header = [NSString stringWithFormat:
            @"=== SplitCar file log | dinh dang %d | phien ban %s | commit %s ===\n"
            @"May: %s | iOS %@ (%@) | SpringBoard PID %d | Session %@\n"
            @"safeMode(ban dau, truoc kiem tra crash)=%d | keepAlive=%d rotation=%d placeholder=%d callMinimize=%d\n"
            @"Luu y: ghi bat dong bo; SpringBoard crash dot ngot co the mat vai dong cuoi. Bo loc chi che UUID/hex dai, khong phai an danh toan dien.",
            SC_LOG_FORMAT, SC_VERSION, SC_COMMIT,
            u.machine, [[UIDevice currentDevice] systemVersion] ?: @"?", SCOSBuild(), getpid(), [[NSUUID UUID] UUIDString],
            SCSafeMode(), SCHookEnabled(kSCHookKeepAlive), SCHookEnabled(kSCHookRotationGuard),
            SCHookEnabled(kSCHookPlaceholder), SCHookEnabled(kSCHookCallMinimize)];

        gQueue = dispatch_queue_create("vn.splitcar.filelog", DISPATCH_QUEUE_SERIAL);
        // Bat nhan dong TRUOC khi gui viec mo file: neu mo file loi, SCFileLogDisable (chay sau tren
        // hang doi) se tat lai va khong bi ghi de. Cac dong xep SAU viec mo file tren hang doi noi tiep.
        atomic_store_explicit(&gAccepting, true, memory_order_release);
        dispatch_async(gQueue, ^{ @autoreleasepool { SCOpenOnQueue(header); } });
    });
}

// NV-04: cho cac dong da xep hang duoc ghi xong, toi da `ms` mili giay. Dung truoc buoc co the lam SpringBoard crash
// de dong log cuoi khong mat. Het thoi gian thi di tiep, khong treo main thread.
void SCFileLogFlush(int ms)
{
    if (!atomic_load_explicit(&gAccepting, memory_order_acquire)) return;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(gQueue, ^{ dispatch_semaphore_signal(done); });
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)ms * NSEC_PER_MSEC));
}
