#import "SCRedact.h"

// Gioi han: khong phai co che an danh toan dien (xem HUONG-DAN).
static NSRegularExpression *gUUID = nil, *gHex = nil;

static void SCRedactInit(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gUUID = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}" options:0 error:nil];
        gHex = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Fa-f]{24,}" options:0 error:nil];
    });
}

#ifdef SC_TEST
static BOOL gForceUnavailable = NO;
void SCRedactForceUnavailableForTest(BOOL v) { gForceUnavailable = v; }
#define SC_FORCED gForceUnavailable
#else
#define SC_FORCED NO
#endif

BOOL SCRedactReady(void) { SCRedactInit(); return gUUID && gHex && !SC_FORCED; }

// 0.2.5-7.3 (Codex 03 3.6): bo loc chua san sang -> KHONG tra chuoi chua loc, ma tra cau co dinh
static NSString *const kSCRedactUnavailable = @"(da bo dong log: bo loc dinh danh khong san sang)";

NSString *SCRedactString(NSString *s)
{
    if (!s.length) return s;
    if (!SCRedactReady()) return kSCRedactUnavailable;
    @try
    {
        NSString *r = [gUUID stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"<id>"];
        return [gHex stringByReplacingMatchesInString:r options:0 range:NSMakeRange(0, r.length) withTemplate:@"<id>"];
    }
    @catch (NSException *e) { return @"(dong log bi bo do loi khi loc dinh danh)"; }
}
