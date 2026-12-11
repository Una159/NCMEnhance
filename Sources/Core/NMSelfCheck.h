#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMSelfCheckSeverity) {
    NMSelfCheckSeverityInfo = 0,
    NMSelfCheckSeverityWarning,
    NMSelfCheckSeverityFailure,
};

@interface NMSelfCheckResult : NSObject
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *detail;
@property(nonatomic,assign,readonly) BOOL passed;
@property(nonatomic,assign,readonly) NMSelfCheckSeverity severity;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,id> *metadata;
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            detail:(NSString *)detail
                            passed:(BOOL)passed
                          severity:(NMSelfCheckSeverity)severity
                          metadata:(NSDictionary<NSString *,id> *)metadata;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NSArray<NMSelfCheckResult *> *NMRunSelfChecks(void);
FOUNDATION_EXPORT NSDictionary *NMSelfCheckSummary(NSArray<NMSelfCheckResult *> *results);
FOUNDATION_EXPORT NSString *NMSelfCheckSeverityTitle(NMSelfCheckSeverity severity);
