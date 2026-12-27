#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger,NMSettingsHomeAction) {
    NMSettingsHomeActionExperience,
    NMSettingsHomeActionInterface,
    NMSettingsHomeActionDiagnostics,
    NMSettingsHomeActionExport,
    NMSettingsHomeActionImport,
    NMSettingsHomeActionReset,
    NMSettingsHomeActionUndo,
    NMSettingsHomeActionCleanup,
    NMSettingsHomeActionPlayback,
    NMSettingsHomeActionPersonalization,
    NMSettingsHomeActionConfiguration,
    NMSettingsHomeActionAbout,
    NMSettingsHomeActionAll, // search only, never a home row
    NMSettingsHomeActionLaboratory,
};

static inline NSString *NMSettingsPanelTitle(NMSettingsHomeAction action) {
    switch (action) {
        case NMSettingsHomeActionExperience: return @"去广告";
        case NMSettingsHomeActionCleanup: return @"界面净化";
        case NMSettingsHomeActionInterface: return @"底栏悬浮液态玻璃";
        case NMSettingsHomeActionPlayback: return @"播放页液态玻璃";
        case NMSettingsHomeActionPersonalization: return @"插件面板";
        case NMSettingsHomeActionDiagnostics: return @"高级设置";
        case NMSettingsHomeActionLaboratory: return @"实验室";
        case NMSettingsHomeActionConfiguration: return @"配置管理";
        case NMSettingsHomeActionAbout: return @"项目状态与开源信息";
        default: return @"";
    }
}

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
