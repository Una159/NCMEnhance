#import <Foundation/Foundation.h>
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMSettingsHome.h"

typedef NS_ENUM(NSUInteger, NMSettingsItemKind) {
    NMSettingsItemKindFeature = 0,
    NMSettingsItemKindExperienceStatistics,
    NMSettingsItemKindDiagnostics,
    NMSettingsItemKindRuntimeInspector,
    NMSettingsItemKindSelfCheck,
    NMSettingsItemKindSettingsProbe,
    NMSettingsItemKindLifecycle,
    NMSettingsItemKindBridgeEvidence,
    NMSettingsItemKindContractVerification,
    NMSettingsItemKindInterfaceVerification,
    NMSettingsItemKindExportNativeVerification,
    NMSettingsItemKindEventLog,
    NMSettingsItemKindExportJSON,
    NMSettingsItemKindExportReport,
    NMSettingsItemKindExportConfiguration,
    NMSettingsItemKindImportConfiguration,
    NMSettingsItemKindResetConfiguration,
    NMSettingsItemKindUndoConfiguration,
    NMSettingsItemKindAbout,
    NMSettingsItemKindVisualPreview,
    NMSettingsItemKindHomeBarStyle,
    NMSettingsItemKindPanelTheme,
};

@interface NMSettingsItem : NSObject
@property(nonatomic,assign,readonly) NMSettingsItemKind kind;
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *detail;
@property(nonatomic,strong,readonly) NMFeatureDescriptor *feature;
+ (instancetype)featureItem:(NMFeatureDescriptor *)feature;
+ (instancetype)actionItem:(NMSettingsItemKind)kind
                     title:(NSString *)title
                    detail:(NSString *)detail;
@end

@interface NMSettingsSection : NSObject
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *footer;
@property(nonatomic,copy,readonly) NSArray<NMSettingsItem *> *items;
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            footer:(NSString *)footer
                             items:(NSArray<NMSettingsItem *> *)items;
@end

typedef NS_ENUM(NSUInteger, NMSettingsFeatureFilter) {
    NMSettingsFeatureFilterAll = 0,
    NMSettingsFeatureFilterEnabled,
    NMSettingsFeatureFilterDisabled,
    NMSettingsFeatureFilterUnavailable,
    NMSettingsFeatureFilterObserved,
    NMSettingsFeatureFilterReady,
};

// Current feature choices shared by settings, global search and debug menus.
FOUNDATION_EXPORT NSArray<NMFeatureDescriptor *> *NMSettingsFocusedFeatures(void);

@interface NMSettingsDataSource : NSObject
@property(nonatomic,copy,readonly) NSArray<NMSettingsSection *> *sections;
@property(nonatomic,copy,readonly) NSString *query;
@property(nonatomic,assign,readonly) NMFeatureCategory selectedCategory;
@property(nonatomic,assign,readonly) BOOL enabledOnly;
@property(nonatomic,assign,readonly) NMSettingsFeatureFilter featureFilter;
// A category builds only its own rows. The home page requests the global
// index lazily and uses one query pass for all categories.
- (instancetype)initWithFeatureCategory:(NMFeatureCategory)category;
+ (instancetype)globalSearchDataSource;
// The Pro presentation projects the same registry; no preference IDs change.
- (instancetype)initWithPanelAction:(NMSettingsHomeAction)action;
// YES only when the new section/row membership requires a table reload.
// Enabled/disabled filters always re-read live preferences.
- (BOOL)updateQuery:(NSString *)query featureFilter:(NMSettingsFeatureFilter)filter;
- (void)reload;
- (void)applySearchQuery:(NSString *)query;
- (void)applyFeatureCategory:(NMFeatureCategory)category;
- (void)applyEnabledOnly:(BOOL)enabledOnly;
- (void)applyFeatureFilter:(NMSettingsFeatureFilter)filter;
- (NMSettingsSection *)sectionAtIndex:(NSInteger)section;
- (NMSettingsItem *)itemAtIndexPath:(NSIndexPath *)indexPath;
@end
