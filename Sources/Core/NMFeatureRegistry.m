#import "NMFeatureRegistry.h"
#import "NMPreferences.h"
#import "NMCompatibility.h"
#import "NMDiagnostics.h"

@implementation NMFeatureDescriptor
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                featureDescription:(NSString *)featureDescription
                     preferenceKey:(NSString *)preferenceKey
                    defaultEnabled:(BOOL)defaultEnabled
                          category:(NMFeatureCategory)category
                      availability:(NMFeatureAvailability)availability
                   requiredClasses:(NSArray<NSString *> *)requiredClasses {
    self = [super init];
    if (!self) return nil;
    _identifier = [identifier copy];
    _title = [title copy];
    _featureDescription = [featureDescription copy];
    _preferenceKey = [preferenceKey copy];
    _defaultEnabled = defaultEnabled;
    _category = category;
    _availability = availability;
    _requiredClasses = [requiredClasses copy] ?: @[];
    return self;
}
@end

static NMFeatureAvailability NMAvailabilityForClasses(NSArray<NSString *> *classes, BOOL verified) {
    if (classes.count == 0) return NMFeatureAvailabilityReady;
    BOOL allPresent = YES;
    for (NSString *name in classes) {
        if (!NMCompatibilityClassAvailable(name)) {
            allPresent = NO;
            break;
        }
    }
    if (!allPresent) return NMFeatureAvailabilityUnavailable;
    return verified ? NMFeatureAvailabilityReady : NMFeatureAvailabilityObserved;
}

NSArray<NMFeatureDescriptor *> *NMAllFeatures(void) {
    static NSArray<NMFeatureDescriptor *> *features;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NMFeatureDescriptor *launch = [[NMFeatureDescriptor alloc]
            initWithIdentifier:@"experience.launch_ad"
            title:@"自动跳过开屏广告"
            featureDescription:@"调用网易云音乐已验证的原生 skipAction，不模拟点击坐标。"
            preferenceKey:NMPreferenceAutoSkipLaunchAd
            defaultEnabled:YES
            category:NMFeatureCategoryExperience
            availability:NMAvailabilityForClasses(@[@"NMLaunchAdSubBaseView"], YES)
            requiredClasses:@[@"NMLaunchAdSubBaseView"]];

        NMFeatureDescriptor *ads = [[NMFeatureDescriptor alloc]
            initWithIdentifier:@"experience.internal_ads"
            title:@"内部广告组件清理"
            featureDescription:@"仅处理明确识别的广告视图类，不修改会员、支付或内容权限。"
            preferenceKey:NMPreferenceInternalAdFilter
            defaultEnabled:YES
            category:NMFeatureCategoryExperience
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];

        NMFeatureDescriptor *popups = [[NMFeatureDescriptor alloc]
            initWithIdentifier:@"experience.popup_suppression"
            title:@"干扰弹窗清理"
            featureDescription:@"抑制已确认的营销和功能引导弹窗，保留登录、权限、支付与安全提示。"
            preferenceKey:NMPreferencePopupSuppression
            defaultEnabled:YES
            category:NMFeatureCategoryExperience
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];

        NMFeatureDescriptor *appearance=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.adaptive_settings"
            title:@"自适应设置外观"
            featureDescription:@"设置页跟随网易云与系统深浅色，并优化原生信息层级。"
            preferenceKey:NMPreferenceAdaptiveSettingsAppearance
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *observer=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.runtime_observer"
            title:@"主界面组件观察"
            featureDescription:@"只观察网易云已加载的导航、标签、搜索与播放组件，不修改布局；用于建立版本适配基线。"
            preferenceKey:NMPreferenceInterfaceHierarchyObserver
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *visual=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.verified_visual_adapter"
            title:@"主界面圆角优化"
            featureDescription:@"对网易云导航、搜索、底栏与播放条应用可逆的圆角与连续曲线优化，关闭后恢复原样。"
            preferenceKey:NMPreferenceInterfaceVerifiedVisualAdapter
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *glass=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.glass_surface"
            title:@"底栏与播放条玻璃效果"
            featureDescription:@"为已识别的底栏与播放条加入半透明系统模糊层，不拦截点击，关闭后移除。"
            preferenceKey:NMPreferenceInterfaceGlassSurface
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *floatingShadow=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.floating_shadow"
            title:@"底栏与播放条悬浮阴影"
            featureDescription:@"为底栏和播放条加入轻量阴影与悬浮层次，关闭后恢复原始 Layer 状态。"
            preferenceKey:NMPreferenceInterfaceFloatingShadow
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playerSoftening=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.player_softening"
            title:@"播放页背景柔化"
            featureDescription:@"为大型播放器与播放页容器加入轻量半透明柔化层，关闭后恢复原始显示。"
            preferenceKey:NMPreferenceInterfacePlayerSoftening
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *navigationDiagnostics=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.navigation_diagnostics"
            title:@"导航组件诊断"
            featureDescription:@"记录网易云导航与标签容器的真实 Runtime 组件，仅观察，不修改宿主行为。"
            preferenceKey:NMPreferenceHostNavigationDiagnostics
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playbackDiagnostics=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.playback_diagnostics"
            title:@"播放界面诊断"
            featureDescription:@"观察播放条与播放器相关 Runtime 组件，为后续原生界面增强建立真机证据。"
            preferenceKey:NMPreferencePlaybackSurfaceDiagnostics
            defaultEnabled:YES
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        features = @[launch, ads, popups, appearance, observer, visual, glass, floatingShadow, playerSoftening, navigationDiagnostics, playbackDiagnostics];
    });
    return features;
}

NSArray<NMFeatureDescriptor *> *NMFeaturesInCategory(NMFeatureCategory category) {
    NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(NMFeatureDescriptor *feature, NSDictionary *bindings) {
        return feature.category == category;
    }];
    return [NMAllFeatures() filteredArrayUsingPredicate:predicate];
}

NMFeatureDescriptor *NMFeatureWithIdentifier(NSString *identifier) {
    if (identifier.length == 0) return nil;
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        if ([feature.identifier isEqualToString:identifier]) return feature;
    }
    return nil;
}

BOOL NMFeatureIsEnabled(NMFeatureDescriptor *feature) {
    if (!feature || feature.preferenceKey.length == 0) return NO;
    return NMPreferenceBool(feature.preferenceKey, feature.defaultEnabled);
}

void NMSetFeatureEnabled(NMFeatureDescriptor *feature, BOOL enabled) {
    if (!feature || feature.preferenceKey.length == 0) return;
    NMSetPreferenceBool(feature.preferenceKey, enabled);
    NMDiagnosticLog(@"feature preference changed id=%@ enabled=%d", feature.identifier, enabled);
}

NSString *NMFeatureCategoryTitle(NMFeatureCategory category) {
    switch (category) {
        case NMFeatureCategoryExperience: return @"体验优化";
        case NMFeatureCategoryInterface: return @"界面";
        case NMFeatureCategoryDiagnostics: return @"工程诊断";
    }
    return @"其他";
}

NSString *NMFeatureAvailabilityTitle(NMFeatureAvailability availability) {
    switch (availability) {
        case NMFeatureAvailabilityUnavailable: return @"当前版本不可用";
        case NMFeatureAvailabilityObserved: return @"已识别，待验证";
        case NMFeatureAvailabilityReady: return @"可用";
    }
    return @"未知";
}
