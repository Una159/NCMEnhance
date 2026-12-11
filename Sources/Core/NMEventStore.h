#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMEventLevel) {
    NMEventLevelDebug = 0,
    NMEventLevelInfo,
    NMEventLevelWarning,
    NMEventLevelError,
};

@interface NMEvent : NSObject
@property(nonatomic,strong,readonly) NSDate *date;
@property(nonatomic,assign,readonly) NMEventLevel level;
@property(nonatomic,copy,readonly) NSString *category;
@property(nonatomic,copy,readonly) NSString *message;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,id> *metadata;
- (instancetype)initWithLevel:(NMEventLevel)level
                     category:(NSString *)category
                      message:(NSString *)message
                     metadata:(NSDictionary<NSString *,id> *)metadata;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT void NMEventRecord(NMEventLevel level,
                                     NSString *category,
                                     NSString *message,
                                     NSDictionary<NSString *,id> *metadata);
FOUNDATION_EXPORT NSArray<NMEvent *> *NMEventRecent(NSUInteger limit);
FOUNDATION_EXPORT NSArray<NMEvent *> *NMEventRecentInCategory(NSString *category, NSUInteger limit);
FOUNDATION_EXPORT void NMEventClear(void);
FOUNDATION_EXPORT NSDictionary *NMEventStatistics(void);
