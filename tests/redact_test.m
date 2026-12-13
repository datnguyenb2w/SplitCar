// Kiem thu hoi quy bo loc dinh danh (SC-036) sau khi tach sang SCRedact.mm (0.2.5-7.2).
// Chay tren macOS CI: clang -fobjc-arc -framework Foundation tests/redact_test.m src/SCRedact.mm
#import <Foundation/Foundation.h>
#import "../src/SCRedact.h"

int main(void)
{
    @autoreleasepool
    {
        NSArray *cases = @[
            @[@"", @""],
            @[@"com.zing.mp3 dang chay", @"com.zing.mp3 dang chay"],
            @[@"scene 1A2B3C4D-1111-2222-3333-ABCDEFABCDEF xong", @"scene <id> xong"],
            @[@"hex 0123456789abcdef01234567 het", @"hex <id> het"],              // 24 ky tu -> loc
            @[@"hex 0123456789abcdef0123456 het", @"hex 0123456789abcdef0123456 het"], // 23 ky tu -> giu
            @[@"sceneID:com.app-1A2B3C4D-1111-2222-3333-ABCDEFABCDEF", @"sceneID:com.app-<id>"],
            @[@"pid=1234 <UIScreen 0x10a2b3c4d>", @"pid=1234 <UIScreen 0x10a2b3c4d>"],
        ];
        int fail = 0;
        if (!SCRedactReady()) { printf("SAI: bo loc khong san sang\n"); return 1; }
        for (NSArray *c in cases)
        {
            NSString *got = SCRedactString(c[0]);
            BOOL ok = [got isEqualToString:c[1]];
            printf("%s  '%s' -> '%s'\n", ok ? "DAT" : "SAI", [c[0] UTF8String], [got UTF8String]);
            if (!ok) fail++;
        }
        printf("KET QUA redact: %lu/%lu dat\n", (unsigned long)(cases.count - fail), (unsigned long)cases.count);
        return fail ? 1 : 0;
    }
}
