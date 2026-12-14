#import "NMEventFilter.h"

NSArray<NMEvent *> *NMFilterEvents(NSArray<NMEvent *> *events, NSString *query, NMEventFilterLevel level) {
    NSString *needle=[query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSMutableArray<NMEvent *> *result=[NSMutableArray array];
    for (NMEvent *event in events) {
        if (level==NMEventFilterLevelWarning && event.level!=NMEventLevelWarning) continue;
        if (level==NMEventFilterLevelError && event.level!=NMEventLevelError) continue;
        if (level==NMEventFilterLevelInfo && event.level!=NMEventLevelInfo) continue;
        if (level==NMEventFilterLevelDebug && event.level!=NMEventLevelDebug) continue;
        if (needle.length &&
            [event.category rangeOfString:needle options:NSCaseInsensitiveSearch].location==NSNotFound &&
            [event.message rangeOfString:needle options:NSCaseInsensitiveSearch].location==NSNotFound) continue;
        [result addObject:event];
    }
    return [result copy];
}

NSData *NMExportEvents(NSArray<NMEvent *> *events, NSError **error) {
    NSMutableArray *items=[NSMutableArray arrayWithCapacity:events.count];
    for (NMEvent *event in events) {
        NSMutableDictionary *item=[@{@"time":@([event.date timeIntervalSince1970]),
                                      @"level":@(event.level),
                                      @"category":event.category ?: @"",
                                      @"message":event.message ?: @""} mutableCopy];
        NSDictionary *representation=[event dictionaryRepresentation];
        if ([representation[@"metadataOmitted"] boolValue]) item[@"metadataOmitted"]=@YES;
        else item[@"metadata"]=representation[@"metadata"];
        [items addObject:item];
    }
    NSDictionary *report=@{@"format":@"NCMEnhance.events", @"version":@1,
                           @"exportedAt":@([[NSDate date] timeIntervalSince1970]),
                           @"events":items};
    return [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:error];
}
