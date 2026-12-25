#import <Foundation/Foundation.h>
#import "../Sources/Core/NMDiagnostics.h"
#include <stdlib.h>
#include <math.h>

static void Require(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
static void CheckLogAccounting(void) {
    NSDictionary *metrics=NMDiagnosticLogStatistics();
    NSUInteger accepted=[metrics[@"accepted"] unsignedIntegerValue];
    Require(accepted==[metrics[@"written"] unsignedIntegerValue]+
                      [metrics[@"pending"] unsignedIntegerValue]+
                      [metrics[@"dropped"] unsignedIntegerValue]+
                      [metrics[@"failed"] unsignedIntegerValue],@"all records accounted for");
}

static void CheckReadBarrier(void) {
    for (NSUInteger i=0;i<8;i++) {
        NMDiagnosticLog(@"barrier-%02lu-done",(unsigned long)i);
        NSString *needle=[NSString stringWithFormat:@"barrier-%02lu-done",(unsigned long)i];
        Require([NMDiagnosticReadLog() containsString:needle],@"synchronous read sees preceding append");
    }
    dispatch_apply(8,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t worker) {
        @autoreleasepool {
            for (NSUInteger j=0;j<12;j++) {
                NMDiagnosticLog(@"batch/%zu/%02lu/end",worker,(unsigned long)j);
                CheckLogAccounting();
            }
            NSString *needle=[NSString stringWithFormat:@"batch/%zu/11/end",worker];
            Require([NMDiagnosticReadLog() containsString:needle],@"concurrent readers see their own writes");
        }
    });
    NSString *log=NMDiagnosticReadLog();
    for (NSUInteger worker=0;worker<8;worker++) {
        NSUInteger cursor=0;
        for (NSUInteger j=0;j<12;j++) {
            NSString *needle=[NSString stringWithFormat:@"batch/%lu/%02lu/end",(unsigned long)worker,(unsigned long)j];
            NSRange found=[log rangeOfString:needle options:0 range:NSMakeRange(cursor,log.length-cursor)];
            Require(found.location!=NSNotFound,@"per-producer FIFO");
            cursor=NSMaxRange(found);
        }
    }
    NSDictionary *metrics=NMDiagnosticLogStatistics();
    Require([metrics[@"pending"] unsignedIntegerValue]==0,@"read drained pending work");
    Require([metrics[@"written"] unsignedIntegerValue]==64+8+8*12,@"no duplicate or lost writes");
    Require([metrics[@"dropped"] unsignedIntegerValue]==0,@"normal bursts not dropped");
    Require([metrics[@"failed"] unsignedIntegerValue]==0,@"normal writes successful");
    CheckLogAccounting();
}

static void CheckLogBoundaries(NSString *path) {
    // The tail starts exactly at the first retained byte. Keep that first line.
    NSString *prefix=[@"" stringByPaddingToLength:600*1024 withString:@"x" startingAtIndex:0];
    NSString *retained=[@"first-retained\n" stringByPaddingToLength:512*1024 withString:@"a\n" startingAtIndex:0];
    NSString *fixture=[NSString stringWithFormat:@"%@\n%@",prefix,retained];
    Require([fixture writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil],@"boundary fixture");
    Require([NMDiagnosticReadLog() isEqualToString:retained],@"exact line boundary retained");
    NSMutableString *message=[NSMutableString stringWithString:
        [@"" stringByPaddingToLength:16383 withString:@"b" startingAtIndex:0]];
    [message appendString:@"🎵-beyond-limit"];
    NMDiagnosticLog(@"%@",message);
    [message setString:@"mutated-after-call"];
    NSString *log=NMDiagnosticReadLog();
    Require([log containsString:@"bbb…"] && ![log containsString:@"beyond-limit"],@"no split surrogate");
    Require(![log containsString:@"mutated-after-call"],@"log arguments detached before returning");
}

static void CheckExportSnapshot(void) {
    NSMutableString *title=[NSMutableString stringWithString:@"设置"];
    NSMutableArray *rows=[NSMutableArray arrayWithObjects:title,@YES,@0,NSNull.null,nil];
    NSMutableDictionary *source=[@{@"rows":rows} mutableCopy];
    NSDictionary *frozen=NMDiagnosticDetachedJSON(source);
    [title setString:@"changed"];
    [rows removeAllObjects];
    [source removeAllObjects];
    Require([frozen isEqual:@{@"rows":@[@"设置",@YES,@0,NSNull.null]}],@"worker payload is a deep snapshot");
    Require(!NMDiagnosticDetachedJSON(@{@"bad":[NSDate date]}),@"unsupported value rejected");
    Require(!NMDiagnosticDetachedJSON((NSDictionary *)@{@42:@"non-string"}),@"non-string key rejected");
    Require(!NMDiagnosticDetachedJSON(@{@"bad":@(NAN)}),@"non-finite numbers rejected");
    id nested=@"end";
    for (NSUInteger i=0;i<70;i++) nested=@[nested];
    Require(!NMDiagnosticDetachedJSON(@{@"nested":nested}),@"bounded snapshot depth");

    NSError *error=nil;
    Require(!NMDiagnosticWriteJSONFile(@{@"bad":[NSDate date]},NO,&error) && error,@"invalid JSON fails cleanly");
    NSURL *json=NMDiagnosticWriteJSONFile(frozen,NO,&error);
    Require(json && !error,@"JSON write clears earlier error");
    NSURL *second=NMDiagnosticWriteJSONFile(frozen,NO,&error);
    NSURL *verification=NMDiagnosticWriteJSONFile(frozen,YES,&error);
    Require(second && verification && ![json isEqual:second],@"independent export paths");
    NSData *serialized=[NSData dataWithContentsOfURL:json];
    Require([[NSJSONSerialization JSONObjectWithData:serialized options:0 error:nil] isEqual:frozen],
            @"JSON round trip");
    Require([verification.lastPathComponent hasPrefix:@"native-settings-verification-"],@"verification name");
    Require(!NMDiagnosticWriteConfigurationFile([NSData data],&error) && error,@"empty backup rejected");
    NSURL *settings=NMDiagnosticWriteConfigurationFile(serialized,&error);
    Require(settings && !error && [[NSData dataWithContentsOfURL:settings] isEqual:serialized],@"preserve configuration bytes");
    Require(!NMDiagnosticWriteTextFile(@"",&error) && error,@"empty summary rejected");
    NMDiagnosticLog(@"just-before-export");
    NSURL *report=NMDiagnosticWriteTextFile(@"报告正文",&error);
    Require(report && !error,@"combined report saved");
    NSString *text=[NSString stringWithContentsOfURL:report encoding:NSUTF8StringEncoding error:nil];
    Require([text hasPrefix:@"报告正文"] && [text containsString:@"just-before-export"],@"report drains queued logs");
    // Complete export is one attachment with lossless, independently
    // recoverable structured sections and the existing runtime-log barrier.
    NSDictionary *snapshot=@{@"schema":@24,@"host":@{@"version":@"9.6.43"},
        @"events":@[@{@"message":@"中文\nmultiline"}]};
    NSDictionary *native=@{@"schema":@1,@"candidate":@{@"blockers":@[@"类不可用"]}};
    NMDiagnosticLog(@"before-unified-report");
    NSURL *full=NMDiagnosticWriteFullReport(@"统一诊断摘要",snapshot,native,&error);
    Require(full && !error && [full.pathExtension isEqual:@"txt"],@"one full TXT attachment");
    NSString *complete=[NSString stringWithContentsOfURL:full encoding:NSUTF8StringEncoding error:nil];
    Require([complete hasPrefix:@"统一诊断摘要"] &&
            [complete containsString:@"before-unified-report"],@"complete summary and runtime log");
    NSArray<NSString *> *labels=@[@"DIAGNOSTIC SNAPSHOT JSON",@"NATIVE SETTINGS VERIFICATION JSON"];
    NSArray<NSDictionary *> *expected=@[snapshot,native];
    for (NSUInteger i=0;i<labels.count;i++) {
        NSString *begin=[NSString stringWithFormat:@"===== BEGIN %@ =====\n",labels[i]];
        NSString *end=[NSString stringWithFormat:@"\n===== END %@ =====",labels[i]];
        NSRange start=[complete rangeOfString:begin], finish=[complete rangeOfString:end];
        Require(start.location!=NSNotFound && finish.location!=NSNotFound &&
                NSMaxRange(start)<finish.location,@"stable complete section boundaries");
        NSString *payload=[complete substringWithRange:NSMakeRange(NSMaxRange(start),finish.location-NSMaxRange(start))];
        id decoded=[NSJSONSerialization JSONObjectWithData:[payload dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        Require([decoded isEqual:expected[i]],@"structured report section round trip");
    }
    Require(!NMDiagnosticWriteFullReport(@"摘要",snapshot,nil,&error) && error,
            @"missing verification cannot silently produce partial report");
    Require(!NMDiagnosticWriteFullReport(@"摘要",@{@"bad":[NSDate date]},native,&error) && error,
            @"invalid structured snapshot cannot silently produce partial report");
    Require(!NMDiagnosticWriteFullReport(@"摘要",snapshot,@{@"bad":[NSDate date]},&error) && error,
            @"invalid verification cannot silently produce partial report");
    NSURL *fullSecond=NMDiagnosticWriteFullReport(@"再次导出",snapshot,native,&error);
    Require(fullSecond && !error && ![fullSecond isEqual:full],@"each complete export has distinct path");
    NSFileManager *manager=NSFileManager.defaultManager;
    [manager removeItemAtURL:full error:nil];
    Require([manager fileExistsAtPath:fullSecond.path],@"complete report cleanup preserves other share");
    [manager removeItemAtURL:json error:nil];
    Require([manager fileExistsAtPath:second.path],@"cleanup leaves other requests intact");
    for (NSURL *url in @[second,verification,settings,report,fullSecond]) [manager removeItemAtURL:url error:nil];
}

static void CheckWriteFailure(NSString *path) {
    NSFileManager *manager=NSFileManager.defaultManager;
    [manager removeItemAtPath:path error:nil];
    Require([manager createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:nil],
            @"create unwritable target");
    NMDiagnosticLog(@"blocked-by-directory");
    (void)NMDiagnosticReadLog();
    Require([NMDiagnosticLogStatistics()[@"failed"] unsignedIntegerValue]==1,@"failed write reported");
    [manager removeItemAtPath:path error:nil];
    NMDiagnosticLog(@"writer-resumed");
    Require([NMDiagnosticReadLog() containsString:@"writer-resumed"],@"writer recovers after I/O failure");
    CheckLogAccounting();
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
        CheckReadBarrier();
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
        CheckLogBoundaries(path);
        CheckExportSnapshot();
        CheckWriteFailure(path);
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        NSLog(@"Diagnostic log tests passed");
    }
    return 0;
}
