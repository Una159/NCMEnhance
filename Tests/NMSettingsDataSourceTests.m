#import <Foundation/Foundation.h>
#import "../Sources/Settings/NMSettingsDataSource.h"
#include <stdlib.h>

@implementation NMFeatureDescriptor
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title
                featureDescription:(NSString *)description preferenceKey:(NSString *)key
                    defaultEnabled:(BOOL)enabled category:(NMFeatureCategory)category
                      availability:(NMFeatureAvailability)availability requiredClasses:(NSArray *)classes {
    self=[super init];
    if (self) { _identifier=[identifier copy]; _title=[title copy]; _featureDescription=[description copy];
        _preferenceKey=[key copy]; _defaultEnabled=enabled; _category=category;
        _availability=availability; _requiredClasses=[classes copy]; }
    return self;
}
@end
static NSUInteger registryReads;
static NSUInteger preferenceReads;
NSArray<NMFeatureDescriptor *> *NMAllFeatures(void) {
    registryReads++;
    static NSArray *features; static dispatch_once_t once;
    dispatch_once(&once,^{
        features=@[
          [[NMFeatureDescriptor alloc] initWithIdentifier:@"experience.ads" title:@"广告清理" featureDescription:@"隐藏推广" preferenceKey:@"ads" defaultEnabled:NO category:NMFeatureCategoryExperience availability:NMFeatureAvailabilityReady requiredClasses:@[]],
          [[NMFeatureDescriptor alloc] initWithIdentifier:@"interface.glass" title:@"玻璃效果" featureDescription:@"底栏" preferenceKey:@"glass" defaultEnabled:NO category:NMFeatureCategoryInterface availability:NMFeatureAvailabilityReady requiredClasses:@[]],
          [[NMFeatureDescriptor alloc] initWithIdentifier:@"experience.unavailable" title:@"不可用示例" featureDescription:@"测试" preferenceKey:@"missing" defaultEnabled:NO category:NMFeatureCategoryExperience availability:NMFeatureAvailabilityUnavailable requiredClasses:@[]],
          [[NMFeatureDescriptor alloc] initWithIdentifier:@"experience.observed" title:@"待验证示例" featureDescription:@"测试" preferenceKey:@"observed" defaultEnabled:NO category:NMFeatureCategoryExperience availability:NMFeatureAvailabilityObserved requiredClasses:@[]]
        ];
    });
    return features;
}
static NSMutableSet<NSString *> *enabledFeatures;
BOOL NMFeatureIsEnabled(NMFeatureDescriptor *feature) {
    preferenceReads++;
    return [enabledFeatures containsObject:feature.identifier];
}
NSString *NMFeatureCategoryTitle(NMFeatureCategory category) {
    return category==NMFeatureCategoryExperience?@"体验":category==NMFeatureCategoryInterface?@"界面":@"诊断";
}
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
static NSIndexPath *Path(NSUInteger section,NSUInteger row) {
    NSUInteger indexes[2]={section,row};
    return [NSIndexPath indexPathWithIndexes:indexes length:2];
}
static void CheckGlobalIndex(void) {
    NSUInteger before=registryReads;
    NMSettingsDataSource *global=[NMSettingsDataSource globalSearchDataSource];
    Check(registryReads==before+1,@"global search builds a single registry index");
    NSMutableSet *sections=[NSMutableSet set];
    NSMutableSet *features=[NSMutableSet set];
    NSMutableSet *actions=[NSMutableSet set];
    for (NMSettingsSection *section in global.sections) {
        Check(section.items.count>0,@"no phantom empty sections");
        Check(![sections containsObject:section.identifier],@"unique section identities");
        [sections addObject:section.identifier];
        for (NMSettingsItem *item in section.items) {
            if (item.kind==NMSettingsItemKindFeature) {
                Check(![features containsObject:item.feature.identifier],@"no duplicate switches");
                [features addObject:item.feature.identifier];
            } else {
                Check(![actions containsObject:@(item.kind)],@"no duplicate actions");
                [actions addObject:@(item.kind)];
            }
        }
    }
    Check(features.count==4 && actions.count==19,@"full feature and action catalog");
    Check([sections containsObject:@"interface"] && [sections containsObject:@"experience"],@"distinct category IDs");
    Check([actions containsObject:@(NMSettingsItemKindAbout)],@"global about retained");
    Check([global updateQuery:@"视觉预览" featureFilter:NMSettingsFeatureFilterAll],@"preview is searchable");
    Check(global.sections.count==1 && [global sectionAtIndex:0].items.count==1 &&
          [global itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindVisualPreview,@"one preview action, not a preference");
    [global updateQuery:@"验收记录" featureFilter:NMSettingsFeatureFilterAll];
    Check(global.sections.count==1 && [global sectionAtIndex:0].items.count==1 &&
          [global itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindVisualPreview,@"review found through preview");
    [global updateQuery:@"预览" featureFilter:NMSettingsFeatureFilterEnabled];
    Check(!global.sections.count,@"preview cannot masquerade as enabled");
    [global updateQuery:@"预览" featureFilter:NMSettingsFeatureFilterDisabled];
    Check(!global.sections.count,@"preview cannot masquerade as disabled");
    Check([global updateQuery:@"界面 GLASS" featureFilter:NMSettingsFeatureFilterAll],@"mixed query changes rows");
    Check(global.sections.count==1 && [global sectionAtIndex:0].items.count==1,@"only one match");
    NSArray *snapshot=global.sections;
    Check(![global updateQuery:@"  界面   GLASS\n" featureFilter:NMSettingsFeatureFilterAll],@"equivalent whitespace");
    Check(![global updateQuery:@"玻璃" featureFilter:NMSettingsFeatureFilterAll],@"equivalent row membership");
    Check(global.sections==snapshot && [global.query isEqual:@"玻璃"],@"reuse stable rows while advancing query");
    Check([global updateQuery:@"no-results" featureFilter:NMSettingsFeatureFilterAll],@"first empty list");
    Check(![global updateQuery:@"still-no-results" featureFilter:NMSettingsFeatureFilterAll],@"empty to empty does not reload");
    Check([global updateQuery:@"关于" featureFilter:NMSettingsFeatureFilterAll],@"about section searchable");
    Check(global.sections.count==1 && [global itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindAbout,@"about appears once");
    Check([global updateQuery:@"导出" featureFilter:NMSettingsFeatureFilterAll],@"search export actions");
    Check([global sectionAtIndex:0].items.count==4,@"four exports in the catalog");
    Check(registryReads==before+1,@"typing does not rebuild the index");
    NMSettingsDataSource *second=[NMSettingsDataSource globalSearchDataSource];
    [second applySearchQuery:@"玻璃"];
    Check([global.query isEqual:@"导出"] && [global sectionAtIndex:0].items.count==4,@"independent controller state");
    [global applyFeatureCategory:NMFeatureCategoryInterface];
    Check(!global.sections.count,@"returning to a category keeps the query but not global actions");
    [global applySearchQuery:@""];
    Check(global.sections.count==2,@"single-category index restored");
    Check([global itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindVisualPreview,@"preview precedes saved interface switches");
}

static void CheckCombinedFilter(void) {
    NSUInteger before=registryReads;
    NMSettingsDataSource *category=[[NMSettingsDataSource alloc] initWithFeatureCategory:NMFeatureCategoryDiagnostics];
    Check(registryReads==before+1,@"direct category construction");
    Check(category.sections.count==2 && [[category sectionAtIndex:0].identifier isEqual:@"engineering"],
          @"diagnostics with no switches opens on useful actions");
    for (NMSettingsSection *section in category.sections) Check(section.items.count>0,@"no placeholder footer");
    [category applyFeatureCategory:NMFeatureCategoryExperience];
    [enabledFeatures removeAllObjects];
    [enabledFeatures addObject:@"experience.ads"];
    preferenceReads=0;
    Check([category updateQuery:@"广告" featureFilter:NMSettingsFeatureFilterEnabled],@"combined filter change");
    Check(preferenceReads==3,@"one state pass, not a query pass followed by a filter pass");
    Check([category itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindFeature,@"matching enabled feature");
    Check(![category updateQuery:@"广告" featureFilter:NMSettingsFeatureFilterEnabled],@"same live results are stable");
    [enabledFeatures removeAllObjects];
    Check([category updateQuery:@"广告" featureFilter:NMSettingsFeatureFilterEnabled],@"same query rereads dynamic preferences");
    Check(!category.sections.count,@"last enabled switch no longer displayed");
    Check([category updateQuery:@"广告" featureFilter:NMSettingsFeatureFilterDisabled],@"show disabled switch");
    [enabledFeatures addObject:@"experience.ads"];
    Check([category updateQuery:@"广告" featureFilter:NMSettingsFeatureFilterDisabled],@"disabled list updates in place");
    Check(!category.sections.count,@"no stale disabled result");
    [category updateQuery:@"" featureFilter:NMSettingsFeatureFilterAll];
    NSUInteger reads=preferenceReads;
    for (NSUInteger i=0;i<100;i++) {
        [category updateQuery:(i%2 ? @"清理" : @"广告") featureFilter:NMSettingsFeatureFilterReady];
        Check(category.sections.count==1 && [category sectionAtIndex:0].items.count==1,@"repeat search keeps one feature");
    }
    Check(preferenceReads==reads,@"availability searches need no preference reads");
    [category reload];
    Check([category.query isEqual:@"清理"] && category.featureFilter==NMSettingsFeatureFilterReady &&
          [category sectionAtIndex:0].items.count==1,@"explicit reload keeps query and filter");
}

int main(void) {
    @autoreleasepool {
        enabledFeatures=[NSMutableSet setWithObject:@"experience.ads"];
        NMSettingsDataSource *source=[NMSettingsDataSource new];
        Check(source.sections.count==3,@"experience sections");
        Check([[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:@"experience.ads"],@"experience feature");
        [source applyEnabledOnly:YES];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindFeature,@"enabled only hides actions");
        [enabledFeatures removeObject:@"experience.ads"];
        [source applyEnabledOnly:YES];
        Check(source.sections.count==0,@"no enabled features");
        [source applyEnabledOnly:NO];
        Check(source.sections.count==3,@"clear filter restores sections");
        [source applySearchQuery:@"广告 ADS"];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)]!=nil,@"multi-field search");
        [source applyFeatureCategory:NMFeatureCategoryInterface];
        Check(source.sections.count==0,@"query retained across category change");
        [enabledFeatures addObject:@"interface.glass"];
        [source applyEnabledOnly:YES];
        [source applySearchQuery:@"界面 glass"];
        Check(source.sections.count==1 && [[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:@"interface.glass"],@"interface search");
        [source applySearchQuery:@""];
        Check(source.sections.count==1,@"filter retained after clearing search");
        [source applyEnabledOnly:NO];
        Check(source.sections.count==2,@"clear search");
        [source applyFeatureFilter:NMSettingsFeatureFilterDisabled];
        Check(source.sections.count==0,@"enabled feature excluded from disabled filter");
        [enabledFeatures removeObject:@"interface.glass"];
        [source applyFeatureFilter:NMSettingsFeatureFilterDisabled];
        Check(source.sections.count==1 && [[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:@"interface.glass"],@"disabled only");
        [source applyFeatureFilter:NMSettingsFeatureFilterReady];
        Check(source.sections.count==1,@"ready filter");
        [source applySearchQuery:@"missing"];
        Check(source.sections.count==0,@"search still applies to status filter");
        [source applySearchQuery:@""];
        [source applyFeatureFilter:NMSettingsFeatureFilterUnavailable];
        Check(source.sections.count==0,@"ready feature excluded from unavailable");
        [source applyFeatureFilter:NMSettingsFeatureFilterObserved];
        Check(source.sections.count==0,@"ready feature excluded from observed");
        [source applyFeatureFilter:(NMSettingsFeatureFilter)999];
        Check(source.featureFilter==NMSettingsFeatureFilterAll && source.sections.count==2,@"invalid filter restores all");
        Check([source itemAtIndexPath:Path(99,0)]==nil && [source itemAtIndexPath:Path(0,99)]==nil,@"bounds");
        Check([source itemAtIndexPath:[NSIndexPath indexPathWithIndex:0]]==nil,@"short path");
        [source applyFeatureCategory:NMFeatureCategoryExperience];
        [source applyFeatureFilter:NMSettingsFeatureFilterUnavailable];
        Check(source.sections.count==1 && [[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:@"experience.unavailable"],@"unavailable feature shown");
        [source applyFeatureFilter:NMSettingsFeatureFilterObserved];
        Check(source.sections.count==1 && [[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:@"experience.observed"],@"observed feature shown");
        [source applyFeatureFilter:NMSettingsFeatureFilterAll];
        [source applyFeatureCategory:NMFeatureCategoryDiagnostics];
        [source applySearchQuery:@"工程诊断"];
        Check(source.sections.count==1 && [source sectionAtIndex:0].items.count>1,@"section title search");
        [source applySearchQuery:@"导出 插件 配置"];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindExportConfiguration,@"configuration export discoverable");
        [source applySearchQuery:@"撤销 配置"];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindUndoConfiguration,@"configuration undo discoverable");
        [source applySearchQuery:@"does-not-exist"];
        Check(source.sections.count==0,@"no results");
        CheckGlobalIndex();
        CheckCombinedFilter();
        NSLog(@"Settings data source tests passed");
    }
    return 0;
}
