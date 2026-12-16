#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger,NMSettingsHomeAction) {
    NMSettingsHomeActionExperience,
    NMSettingsHomeActionInterface,
    NMSettingsHomeActionDiagnostics,
    NMSettingsHomeActionExport,
    NMSettingsHomeActionImport,
    NMSettingsHomeActionReset,
    NMSettingsHomeActionUndo,
};

@interface NMSettingsHomeItem : NSObject
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *symbol;
@property(nonatomic,copy,readonly) NSString *detail;
@property(nonatomic,assign,readonly) NMSettingsHomeAction action;
@end

FOUNDATION_EXPORT NSArray<NSString *> *NMSettingsHomeSectionTitles(void);
FOUNDATION_EXPORT NSArray<NSArray<NMSettingsHomeItem *> *> *NMSettingsHomeSections(void);
FOUNDATION_EXPORT NMSettingsHomeItem *NMSettingsHomeItemAt(NSInteger section, NSInteger row);

// Aggregate only plugin-owned pages. No query strings, account data, view
// references or per-event history are retained.
typedef NS_ENUM(NSUInteger,NMSettingsPage) {
    NMSettingsPageHome,
    NMSettingsPageExperience,
    NMSettingsPageInterface,
    NMSettingsPageDiagnostics,
    NMSettingsPageCount
};

typedef NS_ENUM(NSUInteger,NMSettingsMeasurement) {
    NMSettingsMeasurementSetup,       // viewDidLoad, synchronous work only
    NMSettingsMeasurementAppearance,  // viewWillAppear through viewDidAppear
    NMSettingsMeasurementFilter,      // query/filter evaluation, without debounce
    NMSettingsMeasurementReload,      // calls to reloadData, not a frame time
    NMSettingsMeasurementCount
};

@interface NMSettingsPageMetrics : NSObject
+ (instancetype)shared;
- (void)record:(NMSettingsMeasurement)measurement page:(NMSettingsPage)page seconds:(NSTimeInterval)seconds;
- (NSArray<NSDictionary *> *)snapshot;
+ (NSString *)detailForPage:(NSDictionary *)page;
@end
