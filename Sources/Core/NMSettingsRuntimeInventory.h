#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface NMSettingsRuntimeInventory : NSObject
@property(nonatomic,copy,readonly) NSDate *capturedAt;
@property(nonatomic,copy,readonly) NSString *captureReason;
@property(nonatomic,copy,readonly) NSString *hostClassName;
@property(nonatomic,copy,readonly) NSString *containerClassName;
@property(nonatomic,copy,readonly) NSArray<NSString *> *visibleCellClasses;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *runtimeClasses;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *candidateViews;
@property(nonatomic,assign,readonly) NSUInteger descendantViewCount;
@property(nonatomic,assign,readonly) BOOL hasTableView;
@property(nonatomic,assign,readonly) BOOL hasCollectionView;
@property(nonatomic,copy,readonly) NSDictionary *contractValidation;
+ (instancetype)captureFromHost:(UIViewController *)host reason:(NSString *)reason;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT void NMRecordSettingsRuntimeInventory(UIViewController *host, NSString *reason);
FOUNDATION_EXPORT NMSettingsRuntimeInventory *NMLatestSettingsRuntimeInventory(void);
FOUNDATION_EXPORT NSArray<NMSettingsRuntimeInventory *> *NMRecentSettingsRuntimeInventories(NSUInteger limit);
FOUNDATION_EXPORT NSDictionary *NMSettingsRuntimeInventorySummary(void);
FOUNDATION_EXPORT NSDictionary *NMSettingsRuntimeInventoryDiff(
    NMSettingsRuntimeInventory *older,
    NMSettingsRuntimeInventory *newer
);
