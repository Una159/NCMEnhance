#import <Foundation/Foundation.h>
#import "NMSettingsRuntimeInventory.h"

typedef NS_ENUM(NSUInteger, NMSettingsDriftSeverity) {
    NMSettingsDriftSeverityNone = 0,
    NMSettingsDriftSeverityLow,
    NMSettingsDriftSeverityMedium,
    NMSettingsDriftSeverityHigh,
};

@interface NMSettingsDriftReport : NSObject
@property(nonatomic,assign,readonly) NMSettingsDriftSeverity severity;
@property(nonatomic,assign,readonly) BOOL hostChanged;
@property(nonatomic,assign,readonly) BOOL containerChanged;
@property(nonatomic,assign,readonly) BOOL listTechnologyChanged;
@property(nonatomic,assign,readonly) BOOL nativeCellSetChanged;
@property(nonatomic,assign,readonly) BOOL runtimeClassSetChanged;
@property(nonatomic,assign,readonly) NSInteger viewCountDelta;
@property(nonatomic,copy,readonly) NSArray<NSString *> *signals;
@property(nonatomic,copy,readonly) NSArray<NSString *> *risks;
@property(nonatomic,copy,readonly) NSDictionary *rawDiff;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NMSettingsDriftReport *NMEvaluateSettingsRuntimeDrift(NMSettingsRuntimeInventory *older,
                                                                        NMSettingsRuntimeInventory *newer);
FOUNDATION_EXPORT NSDictionary *NMSettingsRuntimeDriftSummary(void);
FOUNDATION_EXPORT NSString *NMSettingsDriftSeverityTitle(NMSettingsDriftSeverity severity);
