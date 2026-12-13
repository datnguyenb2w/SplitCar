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

BOOL SCRedactReady(void) { SCRedactInit(); return gUUID && gHex; }

NSString *SCRedactString(NSString *s)
{
    SCRedactInit();
    if (!s.length || !gUUID || !gHex) return s;
    @try
    {
        NSString *r = [gUUID stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"<id>"];
        return [gHex stringByReplacingMatchesInString:r options:0 range:NSMakeRange(0, r.length) withTemplate:@"<id>"];
    }
    @catch (NSException *e) { return @"(dong log bi bo do loi khi loc dinh danh)"; }
}
