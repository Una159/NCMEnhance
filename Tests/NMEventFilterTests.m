#import <Foundation/Foundation.h>
#import "../Sources/Core/NMEventFilter.h"
#include <stdlib.h>
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
static NMEvent *Event(NMEventLevel level,NSString *category,NSString *message) {
    return [[NMEvent alloc] initWithLevel:level category:category message:message metadata:@{}];
}
int main(void) {
    @autoreleasepool {
        NMEvent *info=Event(NMEventLevelInfo,@"settings",@"opened");
        NMEvent *warning=Event(NMEventLevelWarning,@"Network",@"Slow response");
        NMEvent *error=Event(NMEventLevelError,@"network",@"Timeout");
        NSArray *events=@[info,warning,error];
        Check([NMFilterEvents(events,@"",NMEventFilterLevelAll) isEqual:events],@"all retains order");
        Check([NMFilterEvents(events,@" NETWORK ",NMEventFilterLevelAll) isEqual:@[warning,error]],@"trimmed case-insensitive category");
        Check([NMFilterEvents(events,@"timeOUT",NMEventFilterLevelError) isEqual:@[error]],@"message and level");
        Check([NMFilterEvents(events,@"network",NMEventFilterLevelWarning) isEqual:@[warning]],@"warning exact");
        Check(NMFilterEvents(events,@"missing",NMEventFilterLevelAll).count==0,@"no match");
        Check([NMFilterEvents(events,@"network slow",NMEventFilterLevelAll) isEqual:@[warning]],@"terms across event fields");
        Check([NMFilterEvents(events,@"slow response",NMEventFilterLevelWarning) isEqual:@[warning]],@"multiple words and level");
        Check(NMFilterEvents(events,@"network absent",NMEventFilterLevelAll).count==0,@"all terms required");
        Check(NMFilterEvents(@[],@"",NMEventFilterLevelAll).count==0,@"empty input");
        NMEvent *debug=Event(NMEventLevelDebug,@"settings",@"trace");
        Check([NMFilterEvents(@[info,debug,error],@"",NMEventFilterLevelInfo) isEqual:@[info]],@"info exact");
        Check([NMFilterEvents(@[info,debug,error],@"settings",NMEventFilterLevelDebug) isEqual:@[debug]],@"debug and category");
        Check(NMFilterEvents(@[info,error],@"",NMEventFilterLevelDebug).count==0,@"no debug entries");
        NMEvent *detailed=[[NMEvent alloc] initWithLevel:NMEventLevelWarning category:@"feature"
                                                          message:@"changed" metadata:@{@"enabled":@YES,@"count":@2}];
        NMEvent *invalid=[[NMEvent alloc] initWithLevel:NMEventLevelError category:@"test"
                                                         message:@"invalid" metadata:@{@"value":[NSDate date]}];
        NSError *errorOut=nil;
        NSData *exported=NMExportEvents(@[detailed,invalid],&errorOut);
        Check(exported!=nil && errorOut==nil,@"event export succeeds");
        NSDictionary *report=[NSJSONSerialization JSONObjectWithData:exported options:0 error:nil];
        NSArray *rows=report[@"events"];
        Check([report[@"format"] isEqual:@"NCMEnhance.events"] && rows.count==2,@"event export format");
        Check([rows[0][@"metadata"][@"enabled"] boolValue] && [rows[0][@"metadata"][@"count"] intValue]==2,@"metadata included");
        Check([rows[1][@"metadataOmitted"] boolValue] && rows[1][@"metadata"]==nil,@"invalid metadata marked");
        NSDictionary *safe=[invalid dictionaryRepresentation];
        Check([NSJSONSerialization isValidJSONObject:safe],@"snapshot event remains JSON serializable");
        Check([safe[@"metadataOmitted"] boolValue] && [safe[@"metadata"] count]==0,@"snapshot marks omitted metadata");
        NSDictionary *normal=[detailed dictionaryRepresentation];
        Check([normal[@"metadata"][@"count"] intValue]==2 && normal[@"metadataOmitted"]==nil,@"snapshot retains valid metadata");
        Check([rows[0][@"message"] isEqual:@"changed"],@"event message retained");
        NSLog(@"Event filter tests passed");
    }
    return 0;
}
