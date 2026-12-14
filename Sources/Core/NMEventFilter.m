#import "NMEventFilter.h"

NSArray<NMEvent *> *NMFilterEvents(NSArray<NMEvent *> *events, NSString *query, NMEventFilterLevel level) {
    NSString *needle=[query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSMutableArray<NMEvent *> *result=[NSMutableArray array];
    for (NMEvent *event in events) {
        if (level==NMEventFilterLevelWarning && event.level!=NMEventLevelWarning) continue;
        if (level==NMEventFilterLevelError && event.level!=NMEventLevelError) continue;
        if (needle.length &&
            [event.category rangeOfString:needle options:NSCaseInsensitiveSearch].location==NSNotFound &&
            [event.message rangeOfString:needle options:NSCaseInsensitiveSearch].location==NSNotFound) continue;
        [result addObject:event];
    }
    return [result copy];
}
