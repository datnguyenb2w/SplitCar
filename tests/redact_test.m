// Kiem thu hoi quy bo loc dinh danh (SC-036) sau khi tach sang SCRedact.mm (0.2.5-7.2).
// Chay tren macOS CI (can -DSC_TEST): clang++ -DSC_TEST -fobjc-arc -x objective-c++ -framework Foundation tests/redact_test.m src/SCRedact.mm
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
        // 0.2.5-7.3 (Codex 03 3.6): bo loc khong san sang -> khong tra chuoi goc
        SCRedactForceUnavailableForTest(YES);
        NSString *raw = @"scene 1A2B3C4D-1111-2222-3333-ABCDEFABCDEF";
        NSString *got = SCRedactString(raw);
        BOOL ok = ![got isEqualToString:raw] && [got containsString:@"bo loc dinh danh khong san sang"] && ![got containsString:@"1A2B3C4D"];
        printf("%s  khong san sang -> '%s'\n", ok ? "DAT" : "SAI", [got UTF8String]);
        if (!ok) fail++;
        SCRedactForceUnavailableForTest(NO);
        printf("KET QUA redact: %lu/%lu dat\n", (unsigned long)(cases.count + 1 - fail), (unsigned long)(cases.count + 1));
        return fail ? 1 : 0;
    }
}
