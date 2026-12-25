#import "NMFeatureRegistry.h"
#import "NMVisualPolicy.h"
#import "NMStrongGlassPolicy.h"
#import "NMFeatureStatus.h"
#import "../Features/NMInterfaceVisualAdapter.h"
#import "NMPreferences.h"
#import "NMCompatibility.h"
#import "NMDiagnostics.h"
#import "NMExperienceSuppressionEngine.h"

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
            defaultEnabled:NO
            category:NMFeatureCategoryExperience
            availability:NMAvailabilityForClasses(@[@"NMLaunchAdSubBaseView"], YES)
            requiredClasses:@[@"NMLaunchAdSubBaseView"]];

        NMFeatureDescriptor *ads = [[NMFeatureDescriptor alloc]
            initWithIdentifier:@"experience.internal_ads"
            title:@"内部广告组件清理"
            featureDescription:@"仅处理明确识别的广告视图类，不修改会员、支付或内容权限。"
            preferenceKey:NMPreferenceInternalAdFilter
            defaultEnabled:NO
            category:NMFeatureCategoryExperience
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];

        NMFeatureDescriptor *popups = [[NMFeatureDescriptor alloc]
            initWithIdentifier:@"experience.popup_suppression"
            title:@"干扰弹窗清理"
            featureDescription:@"抑制已确认的营销和功能引导弹窗，保留登录、权限、支付与安全提示。"
            preferenceKey:NMPreferencePopupSuppression
            defaultEnabled:NO
            category:NMFeatureCategoryExperience
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];

        NMFeatureDescriptor *appearance=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.adaptive_settings"
            title:@"自适应设置外观"
            featureDescription:@"使用更大的说明文字和分隔边距，跟随系统深浅色。"
            preferenceKey:NMPreferenceAdaptiveSettingsAppearance
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *observer=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.runtime_observer"
            title:@"主界面组件观察"
            featureDescription:@"识别已加载的界面组件，不改动布局。"
            preferenceKey:NMPreferenceInterfaceHierarchyObserver
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *visual=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.verified_visual_adapter"
            title:@"主界面圆角优化"
            featureDescription:@"自动匹配底栏、播放条和播放页，关闭后还原圆角。"
            preferenceKey:NMPreferenceInterfaceVerifiedVisualAdapter
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *tabGlass=[[NMFeatureDescriptor alloc]
            initWithIdentifier:NMTabGlassID
            title:@"底栏玻璃"
            featureDescription:@"底栏使用液态玻璃，不支持时使用模糊背景。"
            preferenceKey:NMPreferenceInterfaceTabGlass
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playbarGlass=[[NMFeatureDescriptor alloc]
            initWithIdentifier:NMPlaybarGlassID
            title:@"播放条玻璃"
            featureDescription:@"迷你播放条使用液态玻璃，不支持时使用模糊背景。"
            preferenceKey:NMPreferenceInterfacePlaybarGlass
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *tabShadow=[[NMFeatureDescriptor alloc]
            initWithIdentifier:NMTabShadowID
            title:@"底栏悬浮阴影"
            featureDescription:@"为首页底栏添加阴影。"
            preferenceKey:NMPreferenceInterfaceTabShadow
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playbarShadow=[[NMFeatureDescriptor alloc]
            initWithIdentifier:NMPlaybarShadowID
            title:@"播放条悬浮阴影"
            featureDescription:@"为迷你播放条添加阴影。"
            preferenceKey:NMPreferenceInterfacePlaybarShadow
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playerSoftening=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.player_softening"
            title:@"播放页背景柔化"
            featureDescription:@"打开完整播放页时柔化背景。"
            preferenceKey:NMPreferenceInterfacePlayerSoftening
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *navigationDiagnostics=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.navigation_diagnostics"
            title:@"导航组件诊断"
            featureDescription:@"记录导航与标签容器，不修改页面。"
            preferenceKey:NMPreferenceHostNavigationDiagnostics
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NMFeatureDescriptor *playbackDiagnostics=[[NMFeatureDescriptor alloc]
            initWithIdentifier:@"interface.playback_diagnostics"
            title:@"播放界面诊断"
            featureDescription:@"记录播放条与播放器的组件信息。"
            preferenceKey:NMPreferencePlaybackSurfaceDiagnostics
            defaultEnabled:NO
            category:NMFeatureCategoryInterface
            availability:NMFeatureAvailabilityReady
            requiredClasses:@[]];
        NSMutableArray *catalog=[NSMutableArray arrayWithArray:@[launch, ads, popups, appearance, observer, visual,
                     tabGlass, playbarGlass, tabShadow, playbarShadow, playerSoftening, navigationDiagnostics, playbackDiagnostics]];
        for (NSArray<NSString *> *entry in NMStrongGlassDescriptors()) {
            [catalog addObject:[[NMFeatureDescriptor alloc] initWithIdentifier:NMStrongGlassID(entry[0])
                title:entry[1] featureDescription:entry[2] preferenceKey:NMStrongGlassPreferenceKey(entry[0])
                defaultEnabled:NO category:NMFeatureCategoryInterface
                availability:NMFeatureAvailabilityReady requiredClasses:@[]]];
        }
        features=[catalog copy];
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
    if (NMFeatureRequiresComponentApproval(feature.identifier) || NMIsStrongGlassFeature(feature.identifier))
        NMInterfaceVisualAdapterSettingsChanged();
    if (!enabled) {
        NSString *module=nil;
        if ([feature.identifier isEqualToString:@"experience.internal_ads"]) module=@"internal_ads";
        else if ([feature.identifier isEqualToString:@"experience.popup_suppression"]) module=@"popup_suppression";
        if (module) {
            void (^restore)(void)=^{
                // A later enable must win if the request was queued off the main thread.
                if (!NMFeatureIsEnabled(feature)) [[NMExperienceSuppressionEngine sharedEngine] restoreViewsForModule:module];
            };
            if (NSThread.isMainThread) restore();
            else dispatch_async(dispatch_get_main_queue(),restore);
        }
    }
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
