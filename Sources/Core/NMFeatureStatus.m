#import "NMFeatureStatus.h"
#import "NMVisualPolicy.h"

BOOL NMFeatureRequiresComponentApproval(NSString *identifier) {
    static NSSet<NSString *> *identifiers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        identifiers=[NSSet setWithArray:@[@"interface.verified_visual_adapter", @"interface.glass_surface",
                                          @"interface.floating_shadow", @"interface.player_softening",
                                          NMTabGlassID, NMPlaybarGlassID, NMTabShadowID, NMPlaybarShadowID]];
    });
    return [identifiers containsObject:identifier];
}

NSString *NMFeatureStatusText(NSString *identifier, BOOL enabled, NSInteger availability) {
    if (!enabled) return availability==0 ? @"已关闭 · 当前版本不可用" : @"已关闭";
    if (availability==0) return @"已开启 · 当前版本不可用";
    if (availability==1) return @"已开启 · 版本待验证";
    if (NMFeatureRequiresComponentApproval(identifier)) return @"已开启 · 需已确认组件";
    return @"已开启 · 实际效果待验证";
}
