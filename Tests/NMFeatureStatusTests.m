#import <Foundation/Foundation.h>
#import "../Sources/Core/NMFeatureStatus.h"
#include <stdlib.h>
#import "../Sources/Core/NMVisualPolicy.h"

static void Check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
static void CheckVisualScope(void) {
    for (NSString *identifier in @[NMTabGlassID,NMPlaybarGlassID,NMTabShadowID,NMPlaybarShadowID]) {
        Check(NMFeatureRequiresComponentApproval(identifier),@"every split effect requires approval");
        Check([NMFeatureStatusText(identifier,YES,2) containsString:@"需已确认组件"],@"enabled not treated as applied");
    }
    NSDictionary *approval=@{@"class":@"Fixture",@"role":@"tab",@"approved":@YES};
    Check(NMVisualApprovalMatches(approval,@"Fixture",@"tab"),@"matching approval");
    Check(!NMVisualApprovalMatches(approval,@"Other",@"tab"),@"class mismatch");
    Check(!NMVisualApprovalMatches(approval,@"Fixture",@"playbar"),@"role mismatch");
    for (id value in @[@"bad",@42,NSNull.null,@{},@{@"approved":@YES},
         @{@"class":@"Fixture",@"role":@"tab",@"approved":@"YES"},
         @{@"class":@"Fixture",@"role":@"tab",@"approved":@NO}]) {
        Check(!NMVisualApprovalMatches(value,@"Fixture",@"tab"),@"invalid approval denied");
    }
    // Exhaust all six independent effect bits against each existing scope.
    for (NSUInteger bits=0;bits<64;bits++) {
        NMVisualEffects all=(NMVisualEffects)bits;
        NMVisualEffects tab=NMVisualPlan(@"tab",all,YES,390,84);
        NMVisualEffects bar=NMVisualPlan(@"playbar",all,YES,390,60);
        Check(tab==(all & (NMVisualCorners|NMVisualTabGlass|NMVisualTabShadow)),@"tab scope");
        Check(bar==(all & (NMVisualCorners|NMVisualPlaybarGlass|NMVisualPlaybarShadow)),@"playbar scope");
        Check(!(tab & bar & (NMVisualGlassMask|NMVisualShadowMask)),@"bar effects cannot leak across roles");
        for (NSString *role in @[@"search",@"navigation"])
            Check(NMVisualPlan(role,all,YES,440,90)==(all & NMVisualCorners),@"no bar glass on unrelated surfaces");
        for (NSString *role in @[@"playback",@"player"])
            Check(NMVisualPlan(role,all,YES,440,850)==(all & (NMVisualCorners|NMVisualSoftening)),@"player softening independent");
        for (NSString *role in @[@"tab",@"playbar",@"navigation",@"search",@"playback",@"player"])
            Check(NMVisualPlan(role,all,NO,440,956)==NMVisualNone,@"unapproved always inactive");
        Check(!NMVisualPlan(@"unknown",all,YES,440,956),@"no fallback on unknown roles");
    }
    Check(!NMVisualPlan(@"tab",NMVisualTabGlass,YES,119,36),@"below width threshold");
    Check(!NMVisualPlan(@"playbar",NMVisualPlaybarGlass,YES,120,35),@"below height threshold");
    Check(NMVisualPlan(@"playbar",NMVisualPlaybarGlass,YES,120,36)==NMVisualPlaybarGlass,@"exact glass threshold");
    Check(NMVisualPlan(@"player",NMVisualSoftening,YES,220,140)==NMVisualSoftening,@"exact softening threshold");
    Check(!NMVisualPlan(@"player",NMVisualSoftening,YES,220,139),@"not enough room to soften");
    Check(!NMVisualPlan(@"tab",NMVisualTabShadow,YES,0,60),@"defer before layout");
    Check(!NMVisualPlan(@"tab",NMVisualCorners,YES,NAN,45),@"invalid width");
    Check(!NMVisualPlan(@"playbar",NMVisualPlaybarGlass,YES,400,INFINITY),@"invalid height");
}

int main(void) {
    @autoreleasepool {
        Check([NMFeatureStatusText(@"interface.glass_surface",NO,2) isEqual:@"已关闭"],@"disabled");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,0) isEqual:@"已开启 · 当前版本不可用"],@"unavailable");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,1) isEqual:@"已开启 · 版本待验证"],@"observed");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,2) isEqual:@"已开启 · 需已确认组件"],@"approval");
        Check([NMFeatureStatusText(@"experience.launch_ad",YES,2) isEqual:@"已开启 · 实际效果待验证"],@"requested not applied");
        Check(!NMFeatureRequiresComponentApproval(@"interface.navigation_diagnostics"),@"diagnostics is not an effect");
        CheckVisualScope();
        NSLog(@"Feature status tests passed (64 visual combinations with approval and size gates)");
    }
    return 0;
}
