#import <Foundation/Foundation.h>
#import "../Sources/Core/NMDiagnostics.h"
#include <stdlib.h>

static void Require(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
int main(void) {
    @autoreleasepool {
        NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        dispatch_apply(64,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t index) {
            NMDiagnosticLog(@"event-%03zu-end",index);
        });
        NSString *log=NMDiagnosticReadLog();
        for (NSUInteger i=0;i<64;i++) {
            NSString *needle=[NSString stringWithFormat:@"event-%03lu-end",(unsigned long)i];
            Require([log rangeOfString:needle].location!=NSNotFound,@"concurrent records preserved");
        }
        NSMutableString *fixture=[NSMutableString string];
        for (NSUInteger i=0;i<30000;i++) [fixture appendFormat:@"记录-%05lu-abcdefghijklmnopqrstuvwxyz0123456789\n",(unsigned long)i];
        Require([fixture writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil],@"fixture write");
        NMDiagnosticLog(@"last-marker");
        log=NMDiagnosticReadLog();
        NSDictionary *attrs=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        Require(log!=nil,@"retained UTF-8 is valid");
        Require([log containsString:@"last-marker"],@"newest record retained");
        Require([attrs fileSize]<=1024*1024,@"file trimmed");
        Require([log containsString:@"记录-29999"],@"recent history retained");
        NSLog(@"Diagnostic log tests passed");
    }
    return 0;
}
