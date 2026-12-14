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
        Check(NMFilterEvents(@[],@"",NMEventFilterLevelAll).count==0,@"empty input");
        NSLog(@"Event filter tests passed");
    }
    return 0;
}
