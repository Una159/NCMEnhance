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
NSArray<NMFeatureDescriptor *> *NMAllFeatures(void) {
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
BOOL NMFeatureIsEnabled(NMFeatureDescriptor *feature) { return [enabledFeatures containsObject:feature.identifier]; }
NSString *NMFeatureCategoryTitle(NMFeatureCategory category) {
    return category==NMFeatureCategoryExperience?@"体验":category==NMFeatureCategoryInterface?@"界面":@"诊断";
}
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
static NSIndexPath *Path(NSUInteger section,NSUInteger row) {
    NSUInteger indexes[2]={section,row};
    return [NSIndexPath indexPathWithIndexes:indexes length:2];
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
        NSLog(@"Settings data source tests passed");
    }
    return 0;
}
