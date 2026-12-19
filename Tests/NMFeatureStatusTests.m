#import <Foundation/Foundation.h>
#import "../Sources/Core/NMFeatureStatus.h"
#include <stdlib.h>
#import "../Sources/Core/NMVisualSession.h"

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

static void CheckVerificationIndex(void) {
    NSDictionary *tab=@{@"class":@"SampleTabBar",@"role":@"tab",@"approved":@YES};
    NSDictionary *bar=@{@"class":@"SamplePlayBar",@"role":@"playbar",@"approved":@NO};
    NSDictionary *records=@{
        @"tab|SampleTabBar":tab, @"playbar|SamplePlayBar":bar,
        @"tab|UITableView":@{@"class":@"UITableView",@"role":@"tab",@"approved":@YES},
        @"tab|SearchBox":@{@"class":@"SearchBox",@"role":@"tab",@"approved":@YES},
        @"search|WrongKey":@{@"class":@"SearchBox",@"role":@"search",@"approved":@YES},
        @"player|MediaPlayer":@{@"class":@"MediaPlayer",@"role":@"player",@"approved":@"YES"},
        @"navigation|NavigationBar":NSNull.null, @"bad":@{@"class":@42}
    };
    Check([NMVisualApprovedRoles(records) isEqual:@{@"SampleTabBar":@"tab"}],@"exact approved class and role only");
    Check(!NMVisualRoleForClassName(@"UITableView"),@"table is not a tab bar");
    Check([NMVisualRoleForClassName(@"FooPlayback") isEqual:@"playback"],@"playback preserved");
    Check(!NMVisualApprovedRoles(nil).count,@"empty defaults are opt-in");

    NSDictionary *groups=NMVisualReviewGroups(@[],records);
    Check([groups[@"approved"] count]==1 && ![groups[@"pending"] count],@"saved decision revocable without observer");
    NSDictionary *saved=[groups[@"approved"] firstObject];
    Check([saved[@"approved"] boolValue] && [saved[@"observations"] isEqual:@0],@"do not invent fresh observations");
    NSDictionary *stable=@{@"class":@"SamplePlayBar",@"role":@"playbar",@"stableCandidate":@YES,
                            @"uiView":@YES,@"observations":@2};
    NSArray *candidates=@[
        stable,stable,
        @{@"class":@"SampleTabBar",@"role":@"tab",@"stableCandidate":@YES,@"uiView":@YES,@"observations":@3},
        @{@"class":@"UITableView",@"role":@"tab",@"stableCandidate":@YES,@"uiView":@YES,@"observations":@42},
        @{@"class":@"PlayerRoot",@"role":@"player",@"stableCandidate":@NO,@"uiView":@YES,@"observations":@5},
        @{@"class":@"SearchBar",@"role":@"search",@"stableCandidate":@YES,@"uiView":@YES,@"observations":@1},
        @{@"class":@"Navigation",@"role":@"navigation",@"stableCandidate":@YES,@"uiView":@NO,@"observations":@3},
        @{@"class":@"OtherPlayBar",@"role":@"tab",@"stableCandidate":@YES,@"uiView":@YES,@"observations":@5}
    ];
    groups=NMVisualReviewGroups(candidates,records);
    Check([groups[@"approved"] count]==1 && [groups[@"pending"] count]==1,@"filter unstable, duplicate and incompatible candidates");
    NSDictionary *pending=[groups[@"pending"] firstObject];
    Check([pending[@"class"] isEqual:@"SamplePlayBar"] && [pending[@"rejected"] boolValue],@"prior rejection distinct from pending");
    Check([[[groups[@"approved"] firstObject] objectForKey:@"observations"] isEqual:@3],@"saved and observed rows merged");
}

static void CheckVisualIndices(void) {
    NSHashTable *active=NMVisualWeakIndex(), *idle=NMVisualWeakIndex();
    NSMutableString *a=[@"equal" mutableCopy], *b=[@"equal" mutableCopy];
    NSObject *fresh=[NSObject new];
    Check(a!=b && [a isEqual:b],@"pointer identity fixture");
    Check(NMVisualPlace(active,idle,a,NMVisualStandby,1),@"first idle view");
    Check(NMVisualPlace(active,idle,a,NMVisualStandby,1),@"duplicate does not consume capacity");
    Check(!NMVisualPlace(active,idle,b,NMVisualStandby,1),@"idle index is bounded");
    Check(NMVisualPlace(active,idle,b,NMVisualTrack,1),@"active restoration bypasses idle capacity");
    NSArray *order=NMVisualRefreshOrder(active,idle,@[a,b,fresh,fresh]);
    Check(order.count==3 && order[0]==b && order[1]==a && order[2]==fresh,@"restore before wake, pointer uniqueness");
    NMVisualPlace(active,idle,a,NMVisualTrack,1);
    NMVisualPlace(active,idle,b,NMVisualStandby,1);
    Check([active containsObject:a] && [idle containsObject:b] && ![active containsObject:b] &&
          ![idle containsObject:a],@"switching tests moves membership");
    Check(order[0]==b && order[1]==a,@"edits cannot change the current batch");
    NMVisualPlace(active,idle,a,NMVisualForget,1);
    NMVisualPlace(active,idle,b,NMVisualForget,1);
    Check(!NMVisualRefreshOrder(active,idle,nil).count,@"detach and revoke remove both references");
    __weak NSObject *released;
    @autoreleasepool {
        NSObject *temporary=[NSObject new];
        released=temporary;
        NMVisualPlace(active,idle,temporary,NMVisualStandby,1);
    }
    Check(!released && !idle.allObjects.count,@"standby does not keep a page alive");
    Check(NMVisualPlace(active,idle,fresh,NMVisualStandby,1),@"released capacity reused");
}

static void CheckVisualTransitions(void) {
    NSArray *roles=@[@"tab",@"playbar",@"navigation",@"search",@"player",@"playback"];
    NSUInteger transitions=0;
    for (NSString *role in roles) {
        NMVisualEffects scope=NMVisualScope(role);
        NSObject *view=[NSObject new];
        NSHashTable *active=NMVisualWeakIndex(), *idle=NMVisualWeakIndex();
        for (NSUInteger old=0;old<64;old++) {
            @autoreleasepool {
                for (NSUInteger next=0;next<64;next++) {
                    NMVisualDecision before=NMVisualResolve(role,nil,YES,YES,(NMVisualEffects)old,440,260);
                    Check(NMVisualPlace(active,idle,view,before.disposition,4),@"initial membership");
                    NSArray *batch=NMVisualRefreshOrder(active,idle,nil);
                    Check(batch.count==1 && batch.firstObject==view,@"approved view revisited even if all switches were off");
                    NSString *prior=before.disposition==NMVisualTrack ? role : nil;
                    NMVisualDecision after=NMVisualResolve(role,prior,YES,YES,(NMVisualEffects)next,440,260);
                    NMVisualEffects expected=(NMVisualEffects)(next & scope);
                    Check(after.effects==expected,@"only the final role-specific effects survive");
                    Check(after.disposition==(expected ? NMVisualTrack : NMVisualStandby),@"approved idle remains reachable");
                    Check(NMVisualPlace(active,idle,view,after.disposition,4),@"apply final decision");
                    Check([active containsObject:view]==(expected!=0) && [idle containsObject:view]==(expected==0),
                          @"active and standby remain exclusive");
                    transitions++;
                }
            }
        }
        NMVisualDecision small=NMVisualResolve(role,role,YES,YES,scope,0,20);
        Check(small.disposition==NMVisualTrack && small.effects==0,@"zero bounds wait for layout, not another preference change");
        NMVisualDecision ready=NMVisualResolve(role,role,YES,YES,scope,440,260);
        Check(ready.disposition==NMVisualTrack && ready.effects==scope,@"layout resumes when dimensions are valid");
        Check(NMVisualResolve(role,role,NO,YES,scope,440,260).disposition==NMVisualForget,@"detach");
        Check(NMVisualResolve(role,role,YES,NO,scope,440,260).disposition==NMVisualForget,@"approval withdrawn");
        Check(NMVisualResolve(role,@"different",YES,YES,scope,440,260).disposition==NMVisualForget,@"role changes never transfer ownership");
        Check(NMVisualResolve(role,nil,YES,NO,0,440,260).disposition==NMVisualForget,@"unapproved views never enter standby");
    }
    Check(transitions==24576,@"all old/new switch pairs checked for six roles");
    NSLog(@"Visual transitions passed: %lu",(unsigned long)transitions);
}

static void CheckVisualFeedback(void) {
    NSDictionary *approvals=@{@"SampleTabBar":@"tab",@"SamplePlayBar":@"playbar"};
    NSArray *observations=@[
        @{@"class":@"SampleTabBar",@"width":@390,@"height":@84,
          @"installed":@(NMVisualTabGlass|NMVisualTabShadow|NMVisualPlaybarGlass)},
        @{@"class":@"SampleTabBar",@"width":@100,@"height":@84,@"installed":@0},
        @{@"class":@"SamplePlayBar",@"width":@440,@"height":@30,@"installed":@0},
        @{@"class":@"UnapprovedTabBar",@"width":@440,@"height":@100,@"installed":@(NMVisualTabGlass)}
    ];
    NSDictionary *live=NMVisualLiveMetrics(approvals,observations);
    Check(live.count==6 && [NSJSONSerialization isValidJSONObject:live],@"all effects produce JSON-safe metrics");
    Check([live[NMTabGlassID] isEqual:@{@"approvedClasses":@1,@"attached":@2,@"sizeBlocked":@1,@"mounted":@1,@"paused":@0}],
          @"track classes, instances and actual installs separately");
    Check([live[NMPlaybarGlassID] isEqual:@{@"approvedClasses":@1,@"attached":@1,@"sizeBlocked":@1,@"mounted":@0,@"paused":@0}],
          @"tab install cannot count toward playbar");
    Check([live[NMPlaybarShadowID][@"sizeBlocked"] isEqual:@0],@"glass size threshold does not block shadow");
    Check([live[@"interface.verified_visual_adapter"][@"attached"] isEqual:@3],@"corner scope spans components");
    NSDictionary *snapshot=@{@"liveByFeature":live,@"applicationsByFeature":@{NMPlaybarGlassID:@40}};
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,snapshot) containsString:@"挂载 1/2"],@"partial mount");
    Check([NMFeatureStatusWithVisualSnapshot(NMPlaybarGlassID,YES,2,snapshot) containsString:@"尺寸"],@"prior count not current proof");
    Check([NMFeatureStatusWithVisualSnapshot(NMPlaybarShadowID,YES,2,snapshot) containsString:@"未挂载"],@"eligible but not installed");
    Check([NMFeatureStatusWithVisualSnapshot(@"interface.player_softening",YES,2,snapshot) containsString:@"需先确认"],@"no matching approval");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,NO,2,snapshot) containsString:@"等待还原"],@"pending removal");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,0,snapshot) containsString:@"不可用"],@"availability precedes metrics");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,1,snapshot) containsString:@"待验证"],@"observed version is not ready");
    NSDictionary *empty=@{@"liveByFeature":NMVisualLiveMetrics(approvals,@[])};
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,empty) containsString:@"进入页面"],@"approved but detached");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,NO,2,empty) isEqual:@"已关闭"],@"completed removal");
    NSDictionary *pending=@{@"liveByFeature":live,@"refreshPending":@YES};
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,pending) containsString:@"正在更新"],@"do not present pre-batch state as final");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,nil) isEqual:NMFeatureStatusText(NMTabGlassID,YES,2)],
          @"no snapshot preserves static status");
    Check([NMFeatureStatusWithVisualSnapshot(@"experience.launch_ad",YES,2,snapshot)
           isEqual:NMFeatureStatusText(@"experience.launch_ad",YES,2)],@"nonvisual status unchanged");
}

static void CheckOwnershipLoss(void) {
    // Cross all flag sets, including simultaneous host resets. Geometry and
    // preview masking must never cause a paused bit to be written again.
    NSUInteger cases=0;
    for (NSUInteger requested=0;requested<64;requested++) {
        for (NSUInteger old=0;old<64;old++) {
            for (NSUInteger remaining=0;remaining<64;remaining++) {
                NSUInteger still=old & remaining;
                NMVisualOwnership first=NMVisualResolveOwnership(requested,requested,old,still,0);
                NSUInteger expected=(old & ~still) & requested;
                Check(first.newlyPaused==expected && first.paused==expected,@"only lost, requested properties pause");
                Check(first.applicable==(requested & ~expected),@"other effects remain independent");
                NMVisualOwnership small=NMVisualResolveOwnership(requested,0,first.applicable,first.applicable,first.paused);
                Check(!small.newlyPaused && !small.applicable && small.paused==expected,@"geometry deferral preserves conflicts");
                NMVisualOwnership back=NMVisualResolveOwnership(requested,requested,0,0,small.paused);
                Check(back.applicable==first.applicable && !back.newlyPaused,@"no automatic retry on relayout");
                NMVisualOwnership off=NMVisualResolveOwnership(0,0,back.applicable,0,back.paused);
                Check(!off.paused && !off.newlyPaused && !off.applicable,@"explicit disable clears ownership");
                NMVisualOwnership on=NMVisualResolveOwnership(requested,requested,0,0,off.paused);
                Check(on.applicable==requested,@"re-enable allows a fresh application");
                cases++;
            }
        }
    }
    Check(cases==262144,@"complete ownership matrix");
    NSLog(@"Visual ownership matrix passed: %lu cases",(unsigned long)cases);
    NSDictionary *approved=@{@"TestTabBar":@"tab"};
    NSDictionary *conflict=@{@"class":@"TestTabBar",@"width":@390,@"height":@80,
        @"installed":@(NMVisualTabShadow),@"paused":@(NMVisualTabGlass)};
    NSDictionary *other=@{@"class":@"TestTabBar",@"width":@390,@"height":@80,
        @"installed":@(NMVisualTabGlass)};
    NSDictionary *single=NMVisualLiveMetrics(approved,@[conflict]);
    Check([single[NMTabGlassID][@"paused"] isEqual:@1] && [single[NMTabShadowID][@"mounted"] isEqual:@1],
          @"one property cannot block another");
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,@{@"liveByFeature":single}) containsString:@"重试"],
          @"a paused effect offers a recovery action");
    NSDictionary *mixed=NMVisualLiveMetrics(approved,@[conflict,other]);
    NSString *status=NMFeatureStatusWithVisualSnapshot(NMTabGlassID,YES,2,@{@"liveByFeature":mixed});
    Check([status containsString:@"1/2"] && [status containsString:@"暂停"],@"mixed attachment status remains honest");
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
        CheckVerificationIndex();
        CheckVisualIndices();
        CheckVisualTransitions();
        CheckOwnershipLoss();
        CheckVisualFeedback();
        NSLog(@"Feature status tests passed (64 visual combinations with approval and size gates)");
    }
    return 0;
}
