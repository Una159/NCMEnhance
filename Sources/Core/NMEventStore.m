#import "NMEventStore.h"
#import "NMDiagnostics.h"

static const NSUInteger NMEventMaximumCount = 250;

@interface NMEvent ()
@property(nonatomic,strong,readwrite) NSDate *date;
@property(nonatomic,assign,readwrite) NMEventLevel level;
@property(nonatomic,copy,readwrite) NSString *category;
@property(nonatomic,copy,readwrite) NSString *message;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,id> *metadata;
@end

@implementation NMEvent
- (instancetype)initWithLevel:(NMEventLevel)level
                     category:(NSString *)category
                      message:(NSString *)message
                     metadata:(NSDictionary<NSString *,id> *)metadata {
    self = [super init];
    if (!self) return nil;
    _date = [NSDate date];
    _level = level;
    _category = [category copy] ?: @"general";
    _message = [message copy] ?: @"";
    _metadata = [metadata copy] ?: @{};
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    NSDictionary *metadata=self.metadata ?: @{};
    BOOL valid=[NSJSONSerialization isValidJSONObject:metadata];
    NSMutableDictionary *result=[@{
        @"date": @([self.date timeIntervalSince1970]),
        @"level": @(self.level),
        @"category": self.category ?: @"",
        @"message": self.message ?: @"",
        @"metadata": valid ? metadata : @{}
    } mutableCopy];
    if (!valid) result[@"metadataOmitted"]=@YES;
    return [result copy];
}
@end

static dispatch_queue_t NMEventQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.una159.ncmenhance.events", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static NSMutableArray<NMEvent *> *NMEvents(void) {
    static NSMutableArray<NMEvent *> *events;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        events = [NSMutableArray array];
    });
    return events;
}

void NMEventRecord(NMEventLevel level,
                   NSString *category,
                   NSString *message,
                   NSDictionary<NSString *,id> *metadata) {
    // Avoid copying and enqueuing a diagnostic event when both payloads
    // are empty. This is common in high-frequency observer callbacks.
    if (category.length == 0 && message.length == 0 && metadata.count == 0) return;
    NMEvent *event = [[NMEvent alloc] initWithLevel:level
                                          category:category
                                           message:message
                                          metadata:metadata];
    dispatch_async(NMEventQueue(), ^{
        [NMEvents() addObject:event];
        if (NMEvents().count > NMEventMaximumCount) {
            NSRange range = NSMakeRange(0, NMEvents().count - NMEventMaximumCount);
            [NMEvents() removeObjectsInRange:range];
        }
    });
    NMDiagnosticLog(@"event [%@] %@", category ?: @"general", message ?: @"");
}

NSArray<NMEvent *> *NMEventRecent(NSUInteger limit) {
    __block NSArray *result;
    dispatch_sync(NMEventQueue(), ^{
        NSUInteger count = MIN(limit ?: NMEventMaximumCount, NMEvents().count);
        NSRange range = NSMakeRange(NMEvents().count - count, count);
        result = [[NMEvents() subarrayWithRange:range] reverseObjectEnumerator].allObjects;
    });
    return result ?: @[];
}

NSArray<NMEvent *> *NMEventRecentInCategory(NSString *category, NSUInteger limit) {
    if (category.length == 0) return @[];
    NSUInteger maximum = MIN(limit ?: NMEventMaximumCount, NMEventMaximumCount);
    NSArray<NMEvent *> *events = NMEventRecent(NMEventMaximumCount);
    NSMutableArray<NMEvent *> *result = [NSMutableArray arrayWithCapacity:MIN(maximum, events.count)];
    for (NMEvent *event in events) {
        if (![event.category isEqualToString:category]) continue;
        [result addObject:event];
        if (result.count == maximum) break;
    }
    return result;
}

void NMEventClear(void) {
    dispatch_sync(NMEventQueue(), ^{
        [NMEvents() removeAllObjects];
    });
}

NSDictionary *NMEventStatistics(void) {
    __block NSMutableDictionary *categories = [NSMutableDictionary dictionary];
    __block NSUInteger debugCount = 0;
    __block NSUInteger infoCount = 0;
    __block NSUInteger warningCount = 0;
    __block NSUInteger errorCount = 0;
    dispatch_sync(NMEventQueue(), ^{
        for (NMEvent *event in NMEvents()) {
            NSNumber *value = categories[event.category] ?: @0;
            categories[event.category] = @(value.unsignedIntegerValue + 1);
            switch (event.level) {
                case NMEventLevelDebug: debugCount++; break;
                case NMEventLevelInfo: infoCount++; break;
                case NMEventLevelWarning: warningCount++; break;
                case NMEventLevelError: errorCount++; break;
            }
        }
    });
    return @{
        @"total": @(debugCount + infoCount + warningCount + errorCount),
        @"debug": @(debugCount),
        @"info": @(infoCount),
        @"warning": @(warningCount),
        @"error": @(errorCount),
        @"categories": categories
    };
}
