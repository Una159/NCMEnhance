#import <Foundation/Foundation.h>
#import "../Sources/Settings/NMSettingsDataSource.h"
#import "../Sources/Core/NMVisualPolicy.h"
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
static NSArray<NMFeatureDescriptor *> *testRegistry;
NSArray<NMFeatureDescriptor *> *NMAllFeatures(void) {
    registryReads++;
    if (testRegistry) return testRegistry;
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
static NSArray<NMSettingsItem *> *VisibleItems(NMSettingsDataSource *source) {
    NSMutableArray *rows=[NSMutableArray array];
    for (NMSettingsSection *section in source.sections) [rows addObjectsFromArray:section.items];
    return rows;
}

static NSUInteger CountAction(NMSettingsDataSource *source,NMSettingsItemKind kind) {
    NSUInteger count=0;
    for (NMSettingsItem *row in VisibleItems(source)) if (row.kind==kind) count++;
    return count;
}

static NSSet<NSNumber *> *DiagnosticActions(void) {
    return [NSSet setWithArray:@[@(NMSettingsItemKindDiagnostics),
        @(NMSettingsItemKindInterfaceVerification), @(NMSettingsItemKindExportReport),
        @(NMSettingsItemKindExportConfiguration), @(NMSettingsItemKindImportConfiguration),
        @(NMSettingsItemKindResetConfiguration), @(NMSettingsItemKindUndoConfiguration)]];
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
    NSMutableSet *expectedActions=[DiagnosticActions() mutableCopy];
    [expectedActions addObjectsFromArray:@[@(NMSettingsItemKindExperienceStatistics),
        @(NMSettingsItemKindVisualPreview), @(NMSettingsItemKindAbout)]];
    Check(features.count==4 && [actions isEqualToSet:expectedActions],@"current feature and action catalog");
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
    Check(global.sections.count==2 && VisibleItems(global).count==2,@"one diagnostic export and one configuration export");
    Check(CountAction(global,NMSettingsItemKindExportReport)==1 &&
          CountAction(global,NMSettingsItemKindExportConfiguration)==1,@"one diagnostic and one configuration export");
    [global applySearchQuery:@"诊断 JSON"];
    Check(VisibleItems(global).count==1 && CountAction(global,NMSettingsItemKindExportReport)==1,
          @"old JSON search leads to unified export");
    [global applySearchQuery:@"导出 底栏诊断"];
    Check(VisibleItems(global).count==1 && CountAction(global,NMSettingsItemKindExportReport)==1,
          @"focused bar diagnostic export");
    [global applySearchQuery:@"导出"];
    Check(registryReads==before+1,@"typing does not rebuild the index");
    NMSettingsDataSource *second=[NMSettingsDataSource globalSearchDataSource];
    [second applySearchQuery:@"玻璃"];
    Check([global.query isEqual:@"导出"] && VisibleItems(global).count==2,@"independent controller state");
    [global applyFeatureCategory:NMFeatureCategoryInterface];
    Check(!global.sections.count,@"returning to a category keeps the query but not global actions");
    [global applySearchQuery:@""];
    Check(global.sections.count==3,@"single-category tools, appearance and about restored");
    Check([global itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindVisualPreview,@"preview precedes saved interface switches");
}

static void CheckCombinedFilter(void) {
    NSUInteger before=registryReads;
    NMSettingsDataSource *category=[[NMSettingsDataSource alloc] initWithFeatureCategory:NMFeatureCategoryDiagnostics];
    Check(registryReads==before+1,@"direct category construction");
    Check(category.sections.count==5 && [[category sectionAtIndex:0].identifier isEqual:@"engineering"],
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

static NMFeatureDescriptor *Fixture(NSString *identifier, NSString *title) {
    return [[NMFeatureDescriptor alloc] initWithIdentifier:identifier title:title
        featureDescription:@"说明" preferenceKey:identifier defaultEnabled:NO
        category:NMFeatureCategoryInterface availability:NMFeatureAvailabilityReady requiredClasses:@[]];
}

static void CheckVisualGroups(void) {
    // Deliberately interleave the two surfaces and include an unknown row.
    testRegistry=@[Fixture(@"interface.adaptive_settings",@"自适应设置外观"),
                   Fixture(@"interface.runtime_observer",@"主界面组件观察"),
                   Fixture(@"interface.verified_visual_adapter",@"主界面圆角优化"),
                   Fixture(NMTabGlassID,@"底栏玻璃"),Fixture(NMPlaybarGlassID,@"播放条玻璃"),
                   Fixture(NMTabShadowID,@"底栏悬浮阴影"),Fixture(NMPlaybarShadowID,@"播放条悬浮阴影"),
                   Fixture(@"interface.player_softening",@"播放页背景柔化"),
                   Fixture(@"interface.navigation_diagnostics",@"导航组件诊断"),
                   Fixture(@"interface.playback_diagnostics",@"播放界面诊断"),
                   Fixture(@"interface.future",@"未来选项")];
    [enabledFeatures removeAllObjects];
    NMSettingsDataSource *source=[[NMSettingsDataSource alloc] initWithFeatureCategory:NMFeatureCategoryInterface];
    NSArray *original=source.sections;
    NSArray *identifiers=[original valueForKey:@"identifier"];
    Check([identifiers isEqual:@[@"interface",@"interface.tab",@"interface.playbar",@"interface.appearance",
                                 @"interface.observation",@"about"]],@"stable visual group order");
    Check([source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindVisualPreview &&
          [source itemAtIndexPath:Path(0,1)].kind==NMSettingsItemKindInterfaceVerification,
          @"preview and verification have a single front door");
    Check(CountAction(source,NMSettingsItemKindFeature)==testRegistry.count,@"new settings must not disappear");
    Check([source itemAtIndexPath:Path(3,0)].kind==NMSettingsItemKindHomeBarStyle &&
          CountAction(source,NMSettingsItemKindHomeBarStyle)==1,@"one bar appearance editor in the appearance group");
    Check([[[source sectionAtIndex:1].items valueForKeyPath:@"feature.identifier"] isEqual:@[NMTabGlassID,NMTabShadowID]],
          @"tab-only group");
    Check([[[source sectionAtIndex:2].items valueForKeyPath:@"feature.identifier"] isEqual:@[NMPlaybarGlassID,NMPlaybarShadowID]],
          @"playbar-only group");
    NSDictionary *queries=@{@"底栏 玻璃":NMTabGlassID,@"迷你 播放条 阴影":NMPlaybarShadowID,
                            @"界面 glass tab":NMTabGlassID,@"播放条 glass":NMPlaybarGlassID,
                            @"界面功能 圆角":@"interface.verified_visual_adapter",
                            @"外观 未来":@"interface.future"};
    for (NSString *query in queries) {
        [source applySearchQuery:query];
        Check(VisibleItems(source).count==1 &&
              [[source itemAtIndexPath:Path(0,0)].feature.identifier isEqual:queries[query]],
              [NSString stringWithFormat:@"search scoped correctly: %@",query]);
    }
    [source applySearchQuery:@"界面"];
    Check(CountAction(source,NMSettingsItemKindFeature)==testRegistry.count,@"category search alias survived regrouping");
    [source applySearchQuery:@"验收记录"];
    Check(CountAction(source,NMSettingsItemKindVisualPreview)==1,@"preview search retained");
    [source applySearchQuery:@"主界面组件验证"];
    Check(CountAction(source,NMSettingsItemKindInterfaceVerification)==1,@"local verification route");
    NMSettingsDataSource *global=[NMSettingsDataSource globalSearchDataSource];
    Check(CountAction(global,NMSettingsItemKindInterfaceVerification)==1,@"no duplicate global verification");
    [global applySearchQuery:@"底栏 边距"];
    Check(VisibleItems(global).count==1 && CountAction(global,NMSettingsItemKindHomeBarStyle)==1,
          @"bar style is searchable independently from the effect switch");
    [global applySearchQuery:@"主界面组件验证"];
    Check(VisibleItems(global).count==1 && CountAction(global,NMSettingsItemKindInterfaceVerification)==1,
          @"search returns exactly one destination");
    [source applyFeatureCategory:NMFeatureCategoryDiagnostics];
    Check(CountAction(source,NMSettingsItemKindInterfaceVerification)==1,@"old diagnostics entry remains functional");
    [source applySearchQuery:@""];
    [source applyFeatureCategory:NMFeatureCategoryInterface];

    // Cover every saved combination, including a disappearing last row and
    // a section becoming visible again without rebuilding the registry.
    NSUInteger reads=registryReads;
    for (NSUInteger mask=0;mask<16;mask++) {
        @autoreleasepool {
            NSArray *keys=@[NMTabGlassID,NMTabShadowID,NMPlaybarGlassID,NMPlaybarShadowID];
            [enabledFeatures removeAllObjects];
            for (NSUInteger i=0;i<keys.count;i++) if (mask & (1u<<i)) [enabledFeatures addObject:keys[i]];
            for (NSNumber *filter in @[@(NMSettingsFeatureFilterEnabled),@(NMSettingsFeatureFilterDisabled)]) {
                BOOL enabled=filter.unsignedIntegerValue==NMSettingsFeatureFilterEnabled;
                preferenceReads=0;
                [source updateQuery:@"" featureFilter:(NMSettingsFeatureFilter)filter.unsignedIntegerValue];
                Check(preferenceReads==testRegistry.count,@"filter reads each feature exactly once");
                NSMutableSet *seen=[NSMutableSet set];
                for (NMSettingsSection *section in source.sections) {
                    Check(section.items.count>0,@"no empty groups");
                    for (NMSettingsItem *row in section.items) {
                        Check(row.kind==NMSettingsItemKindFeature &&
                              [enabledFeatures containsObject:row.feature.identifier]==enabled,
                              @"action or wrong switch in filtered results");
                        Check(![seen containsObject:row.feature.identifier],@"no duplicate results");
                        [seen addObject:row.feature.identifier];
                    }
                }
                Check(seen.count==(enabled ? enabledFeatures.count : testRegistry.count-enabledFeatures.count),
                      @"all matching rows accounted for");
            }
        }
    }
    Check(registryReads==reads,@"filtering should not recreate the sections");
    [source applyFeatureFilter:NMSettingsFeatureFilterAll];
    Check([[source.sections valueForKey:@"identifier"] isEqual:identifiers],@"sections restored after filtering");
    // A build with no interface switches must not lose diagnostics.
    testRegistry=@[];
    NMSettingsDataSource *noFeatures=[NMSettingsDataSource globalSearchDataSource];
    Check(!CountAction(noFeatures,NMSettingsItemKindHomeBarStyle),@"no editor when tab glass is missing");
    Check(CountAction(noFeatures,NMSettingsItemKindInterfaceVerification)==1,@"fallback diagnostics verification");
    testRegistry=nil;
}

static void CheckProProjection(void) {
    testRegistry=[NMAllFeatures() arrayByAddingObjectsFromArray:@[
        [[NMFeatureDescriptor alloc] initWithIdentifier:@"experience.launch_ad" title:@"开屏广告"
            featureDescription:@"说明" preferenceKey:@"launch" defaultEnabled:NO
            category:NMFeatureCategoryExperience availability:NMFeatureAvailabilityReady requiredClasses:@[]],
        [[NMFeatureDescriptor alloc] initWithIdentifier:@"experience.ad_surface.banner" title:@"横幅广告"
            featureDescription:@"说明" preferenceKey:@"banner" defaultEnabled:NO
            category:NMFeatureCategoryExperience availability:NMFeatureAvailabilityObserved requiredClasses:@[]],
        Fixture(NMTabGlassID,@"底栏玻璃"),Fixture(NMTabShadowID,@"底栏悬浮阴影"),Fixture(NMPlaybarGlassID,@"播放条玻璃"),
        Fixture(@"interface.runtime_observer",@"组件观察"),Fixture(@"interface.strong.strategy",@"全量强兼"),
        Fixture(@"interface.strong.player",@"播放页控制区"),
        Fixture(@"interface.future",@"未验收新功能")]];
    NMSettingsDataSource *ads=[[NMSettingsDataSource alloc] initWithPanelAction:NMSettingsHomeActionExperience];
    NMSettingsDataSource *bar=[[NMSettingsDataSource alloc] initWithPanelAction:NMSettingsHomeActionInterface];
    NMSettingsDataSource *advanced=[[NMSettingsDataSource alloc] initWithPanelAction:NMSettingsHomeActionDiagnostics];
    NMSettingsDataSource *playback=[[NMSettingsDataSource alloc] initWithPanelAction:NMSettingsHomeActionPlayback];
    NMSettingsDataSource *global=[[NMSettingsDataSource alloc] initWithPanelAction:NMSettingsHomeActionAll];
    Check(CountAction(ads,NMSettingsItemKindFeature)==2 && CountAction(ads,NMSettingsItemKindExperienceStatistics)==1,
        @"Existing ad settings remain together in the single first-level destination");
    Check(CountAction(bar,NMSettingsItemKindFeature)==2 && CountAction(bar,NMSettingsItemKindHomeBarStyle)==1,
        @"Focus only on tab controls and the existing parameter editor");
    for (NMSettingsItem *item in VisibleItems(bar)) if (item.feature)
        Check([@[NMTabGlassID,NMTabShadowID] containsObject:item.feature.identifier],@"Only tab switches belong here");
    Check(CountAction(advanced,NMSettingsItemKindFeature)==0 &&
          CountAction(advanced,NMSettingsItemKindDiagnostics)==1 &&
          CountAction(advanced,NMSettingsItemKindExportReport)==1 &&
          CountAction(advanced,NMSettingsItemKindResetConfiguration)==1,@"Diagnostic and reset actions remain reachable");
    Check(CountAction(playback,NMSettingsItemKindFeature)==1 &&
          [VisibleItems(playback).firstObject.feature.identifier isEqual:@"interface.strong.player"],
          @"full playback has its own focused, existing visual preference");
    Check(CountAction(global,NMSettingsItemKindFeature)==5 &&
          CountAction(global,NMSettingsItemKindInterfaceVerification)==1,@"Search excludes retired settings and duplicates");
    NSMutableSet *debugIDs=[NSMutableSet set], *searchIDs=[NSMutableSet set];
    for (NMFeatureDescriptor *feature in NMSettingsFocusedFeatures()) [debugIDs addObject:feature.identifier];
    for (NMSettingsItem *item in VisibleItems(global)) if (item.feature) [searchIDs addObject:item.feature.identifier];
    Check([debugIDs isEqualToSet:searchIDs] && ![debugIDs containsObject:@"interface.future"] &&
          ![debugIDs containsObject:NMPlaybarGlassID],@"Single-feature tools must use the same focused projection");
    [global applySearchQuery:@"未验收新功能"];
    Check(!global.sections.count,@"retired settings cannot be re-enabled through search");
    testRegistry=nil;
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
        Check(source.sections.count==3,@"clear search");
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
        Check(source.featureFilter==NMSettingsFeatureFilterAll && source.sections.count==3,@"invalid filter restores all");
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
        NSSet<NSNumber *> *expected=DiagnosticActions();
        Check(source.sections.count==4 && VisibleItems(source).count==expected.count,
              @"diagnostics search covers all four current groups");
        for (NSNumber *kind in expected)
            Check(CountAction(source,(NMSettingsItemKind)kind.unsignedIntegerValue)==1,
                  @"each retained diagnostic or configuration action must appear once");
        [source applySearchQuery:@"导出 插件 配置"];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindExportConfiguration,@"configuration export discoverable");
        [source applySearchQuery:@"撤销 配置"];
        Check(source.sections.count==1 && [source itemAtIndexPath:Path(0,0)].kind==NMSettingsItemKindUndoConfiguration,@"configuration undo discoverable");
        [source applySearchQuery:@"does-not-exist"];
        Check(source.sections.count==0,@"no results");
        CheckGlobalIndex();
        CheckProProjection();
        CheckCombinedFilter();
        CheckVisualGroups();
        NSLog(@"Settings data source tests passed");
    }
    return 0;
}
