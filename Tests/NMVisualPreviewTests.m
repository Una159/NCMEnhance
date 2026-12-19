#import <Foundation/Foundation.h>
#import "../Sources/Core/NMVisualPreview.h"
#import "../Sources/Core/NMFeatureStatus.h"
#include <stdlib.h>

static void Check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}

static NSDictionary *Record(NSString *name, NSString *role, BOOL approved) {
    return @{NMVisualRecordKey(name,role):@{@"class":name,@"role":role,@"approved":@(approved)}};
}

static NSDictionary *Approvals(void) {
    NSMutableDictionary *records=[NSMutableDictionary dictionary];
    [records addEntriesFromDictionary:Record(@"FixtureTabBar",@"tab",YES)];
    [records addEntriesFromDictionary:Record(@"FixturePlayBar",@"playbar",YES)];
    [records addEntriesFromDictionary:Record(@"FixturePlayer",@"player",YES)];
    return [records copy];
}

static void CheckEntryGuards(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check(!session.running && !session.activeEffect && ![session snapshotAtUptime:0].count,@"no preview on launch");
    for (NSString *key in @[@"",@"unknown",@"interface.glass_surface",@"interface.floating_shadow",
                             @"interface.runtime_observer",@"experience.launch_ad"]) {
        Check(![session beginIdentifier:key expectedGeneration:0 verificationRecords:Approvals() uptime:10],
              @"legacy, unknown and nonvisual controls are not previews");
    }
    for (NSDictionary *records in @[@{},Record(@"FixtureTabBar",@"tab",NO),
            Record(@"FixturePlayBar",@"playbar",YES),Record(@"FixtureTabBar",@"playbar",YES),
            Record(@"UITableView",@"tab",YES),@{@"tab|FixtureTabBar":@"corrupt"},
            @{@"tab|Wrong":@{@"class":@"FixtureTabBar",@"role":@"tab",@"approved":@YES}}]) {
        Check(![session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:records uptime:10],
              @"missing, stale, mismatched or malformed approval");
    }
    Check(![session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:NAN],
          @"invalid time rejected");
    Check(![session beginIdentifier:NMTabGlassID expectedGeneration:1 verificationRecords:Approvals() uptime:10],
          @"stale sheet refused");
    Check(!session.generation && !session.running,@"failed attempts do not create a session");
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:10],
          @"approved effect accepted");
    Check(![session beginIdentifier:NMPlaybarGlassID expectedGeneration:session.generation
              verificationRecords:Approvals() uptime:11],@"no overlaps");
    Check(session.activeEffect==NMVisualTabGlass,@"attempted overlap cannot replace the effect");
    NMVisualPreviewSession *relaunch=[NMVisualPreviewSession new];
    Check(!relaunch.activeEffect && !relaunch.running && ![relaunch snapshotAtUptime:12].count,
          @"relaunch never resurrects an in-flight preview");
}

static void CheckLifetime(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:100],
          @"start timer");
    NSUInteger first=session.generation;
    NSDictionary *initial=[session snapshotAtUptime:100];
    Check([initial[@"remainingSeconds"] isEqual:@60] && [initial[@"elapsedSeconds"] isEqual:@0],@"sixty seconds initially");
    Check(![session mustExpireAtUptime:159.999] &&
          [[[session snapshotAtUptime:159.999] objectForKey:@"remainingSeconds"] isEqual:@1],
          @"never display zero early");
    Check(![session endGeneration:first reason:NMVisualPreviewEndTimeout uptime:159.99],@"early callback cannot end a test");
    Check([session mustExpireAtUptime:160] && [session mustExpireAtUptime:500],@"exact and delayed deadline");
    Check([session endGeneration:first reason:NMVisualPreviewEndTimeout uptime:500],@"late timer restores");
    NSDictionary *done=[session snapshotAtUptime:800];
    Check(!session.activeEffect && !session.running && [done[@"remainingSeconds"] isEqual:@0] &&
          [done[@"elapsedSeconds"] isEqual:@60] && [done[@"endReason"] isEqual:@"timeout"],@"elapsed time capped");
    Check(![session endGeneration:first reason:NMVisualPreviewEndManual uptime:801],@"completion is idempotent");
    Check([initial[@"active"] boolValue] && [initial[@"remainingSeconds"] isEqual:@60],@"captured status is immutable");
    Check(![session beginIdentifier:NMPlaybarGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:802],
          @"an old menu cannot start a later test");
    Check([session beginIdentifier:NMPlaybarGlassID expectedGeneration:first verificationRecords:Approvals() uptime:803],
          @"second preview");
    Check(![session endGeneration:first reason:NMVisualPreviewEndManual uptime:804],@"old stop action ignored");
    Check(![session endGeneration:first reason:NMVisualPreviewEndTimeout uptime:900],@"old deadline ignored");
    Check(session.running && session.activeEffect==NMVisualPlaybarGlass,@"later session unaffected");
    Check([session endGeneration:session.generation reason:NMVisualPreviewEndManual uptime:810],@"manual stop");
    Check([[[session snapshotAtUptime:990] objectForKey:@"elapsedSeconds"] isEqual:@7],@"completed elapsed time stays frozen");
    NSDictionary *reasons=@{@(NMVisualPreviewEndManual):@"manual",@(NMVisualPreviewEndBackground):@"background",
        @(NMVisualPreviewEndSettings):@"settings",@(NMVisualPreviewEndVerification):@"verification"};
    for (NSNumber *reason in reasons) {
        Check([session beginIdentifier:NMTabShadowID expectedGeneration:session.generation
              verificationRecords:Approvals() uptime:1000],@"begin interruption fixture");
        Check([session endGeneration:session.generation reason:reason.unsignedIntegerValue uptime:1001],@"interruption ends session");
        NSDictionary *state=[session snapshotAtUptime:2000];
        Check(!session.activeEffect && !session.running && [state[@"endReason"] isEqual:reasons[reason]],
              @"stop reason and override removal");
        Check(![NMVisualPreviewEndText(state) isEqual:@"未开始"],@"each stop reason is user-readable");
    }
    Check([session beginIdentifier:NMPlaybarShadowID expectedGeneration:session.generation
          verificationRecords:Approvals() uptime:2010],@"clock fixture");
    Check([session mustExpireAtUptime:2000] && [session mustExpireAtUptime:NAN],@"invalid clocks fail closed");
}

static void CheckEvidence(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:10],@"evidence start");
    NMVisualDecision other={NMVisualTrack,NMVisualPlaybarGlass};
    NMVisualDecision denied={NMVisualForget,NMVisualNone};
    NMVisualDecision small={NMVisualTrack,NMVisualNone};
    NMVisualDecision fit={NMVisualTrack,NMVisualTabGlass};
    [session observeRole:@"playbar" decision:other installed:NMVisualPlaybarGlass];
    [session observeRole:@"tab" decision:denied installed:NMVisualTabGlass];
    Check([[[session snapshotAtUptime:11] objectForKey:@"evidence"] isEqual:@"waiting"],@"unrelated and revoked views ignored");
    [session observeRole:@"tab" decision:small installed:NMVisualNone];
    Check([[[session snapshotAtUptime:12] objectForKey:@"evidence"] isEqual:@"sizeBlocked"],@"size evidence");
    [session observeRole:@"tab" decision:fit installed:NMVisualTabShadow];
    [session observeRole:@"tab" decision:small installed:NMVisualNone];
    Check([[[session snapshotAtUptime:13] objectForKey:@"evidence"] isEqual:@"notMounted"],@"a plan is not a mounted material");
    [session observeRole:@"tab" decision:fit installed:NMVisualTabGlass];
    [session observeRole:@"tab" decision:small installed:NMVisualNone];
    Check(session.didMount,@"later navigation cannot lose successful evidence");
    Check([session endGeneration:session.generation reason:NMVisualPreviewEndBackground uptime:15],@"end evidence");
    NSDictionary *result=[session snapshotAtUptime:20];
    Check([result[@"evidence"] isEqual:@"mounted"] && [NMVisualPreviewResultText(result) containsString:@"曾挂载"],
          @"record is historical, not a visibility claim");
    Check([NSJSONSerialization isValidJSONObject:result] && !result[@"class"] && !result[@"view"],@"only summary data is exported");
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:session.generation verificationRecords:Approvals() uptime:21],
          @"test same item again");
    Check(!session.didMount && [[[session snapshotAtUptime:21] objectForKey:@"evidence"] isEqual:@"waiting"],
          @"previous evidence cannot contaminate a new test");
    [session endGeneration:session.generation reason:NMVisualPreviewEndSettings uptime:23];
    [session observeRole:@"tab" decision:fit installed:NMVisualTabGlass];
    Check(!session.didMount,@"post-stop layout ignored");
}

static void CheckInterruptedPreview(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:0 verificationRecords:Approvals() uptime:0],
          @"begin conflict case");
    [session observeRole:@"tab" decision:(NMVisualDecision){NMVisualTrack,NMVisualTabGlass} installed:NMVisualTabGlass];
    [session recordInterruptionForEffects:NMVisualPlaybarGlass];
    Check(![[session snapshotAtUptime:1][@"interrupted"] boolValue],@"unrelated loss ignored");
    [session recordInterruptionForEffects:NMVisualTabGlass];
    [session endGeneration:session.generation reason:NMVisualPreviewEndManual uptime:2];
    NSDictionary *result=[session snapshotAtUptime:3];
    Check([result[@"evidence"] isEqual:@"mounted"] && [result[@"interrupted"] boolValue],
          @"prior installation and subsequent removal are both recorded");
    Check([NMVisualPreviewResultText(result) containsString:@"暂停"],@"show interruption rather than stale success");
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:session.generation
              verificationRecords:Approvals() uptime:4],@"start after conflict");
    Check(![[session snapshotAtUptime:5][@"interrupted"] boolValue],@"no stale conflict in next test");
}

static void CheckPreviewMatrix(void) {
    NSArray *roles=@[@"tab",@"playbar",@"player",@"playback",@"search",@"navigation"];
    NSArray *sizes=@[@[@0,@0],@[@119,@35],@[@120,@36],@[@220,@140],@[@440,@956]];
    NSDictionary *bits=NMVisualFeatureBits();
    Check(bits.count==6,@"six independent visual effects");
    NSUInteger cases=0;
    for (NSString *identifier in bits) {
        NMVisualPreviewSession *session=[NMVisualPreviewSession new];
        Check([session beginIdentifier:identifier expectedGeneration:0 verificationRecords:Approvals() uptime:1],
              @"approved independent effect");
        NMVisualEffects temporary=session.activeEffect;
        Check(temporary==[bits[identifier] unsignedIntegerValue],@"identifier maps to one specific effect");
        for (NSUInteger mask=0;mask<64;mask++) {
            NMVisualEffects saved=(NMVisualEffects)mask;
            for (NSString *role in roles) {
                for (NSArray *size in sizes) {
                    double w=[size[0] doubleValue],h=[size[1] doubleValue];
                    NMVisualDecision original=NMVisualResolve(role,nil,YES,YES,saved,w,h);
                    NMVisualDecision current=NMVisualResolveWithPreview(role,nil,YES,YES,saved,temporary,w,h);
                    Check(current.effects==NMVisualPlan(role,temporary,YES,w,h),@"only target effect, existing geometry checks");
                    if (original.disposition==NMVisualTrack)
                        Check(current.disposition==NMVisualTrack,@"preserve eligibility for paused saved effects");
                    NMVisualDecision denied=NMVisualResolveWithPreview(role,nil,YES,NO,saved,temporary,w,h);
                    Check(!denied.effects && denied.disposition==NMVisualForget,@"preview never supplies approval");
                    Check(NMVisualResolveWithPreview(role,nil,NO,YES,saved,temporary,w,h).disposition==NMVisualForget,@"detach");
                    Check(NMVisualResolveWithPreview(role,@"different",YES,YES,saved,temporary,w,h).disposition==NMVisualForget,
                          @"role mismatch");
                    NMVisualDecision restored=NMVisualResolveWithPreview(role,nil,YES,YES,saved,NMVisualNone,w,h);
                    Check(restored.effects==original.effects && restored.disposition==original.disposition,@"end restores the saved plan");
                    cases++;
                }
            }
        }
        [session endGeneration:session.generation reason:NMVisualPreviewEndSettings uptime:3];
        Check(NMVisualResolveWithPreview(@"tab",nil,YES,YES,NMVisualTabShadow,session.activeEffect,440,84).effects==NMVisualTabShadow,
              @"a new permanent edit wins, rather than a stale backup");
    }
    Check(cases==11520,@"complete six-effect matrix");
    Check(NMVisualResolveWithPreview(@"tab",nil,YES,YES,NMVisualCorners,NMVisualGlassMask,440,84).effects==NMVisualCorners,
          @"invalid multi-bit preview cannot override saved values");
    NSLog(@"Visual preview matrix passed: %lu cases",(unsigned long)cases);
}

static void CheckStatusSeparation(void) {
    NSDictionary *metrics=NMVisualLiveMetrics(@{@"FixtureTabBar":@"tab"},
        @[@{@"class":@"FixtureTabBar",@"width":@440,@"height":@84,@"installed":@(NMVisualTabGlass)}]);
    NSDictionary *snapshot=@{@"liveByFeature":metrics,@"preview":@{@"active":@YES,@"identifier":NMTabGlassID}};
    NSString *target=NMFeatureStatusWithVisualSnapshot(NMTabGlassID,NO,2,snapshot);
    Check([target containsString:@"临时预览"] && [target containsString:@"已挂载 1/1"] && ![target containsString:@"已开启"],
          @"temporary effect not described as saved");
    Check([NMFeatureStatusWithVisualSnapshot(NMPlaybarGlassID,YES,2,snapshot) containsString:@"暂停"],@"saved visual paused");
    Check([NMFeatureStatusWithVisualSnapshot(NMPlaybarGlassID,NO,2,snapshot) isEqual:@"已关闭"],@"disabled stays disabled");
    Check([NMFeatureStatusWithVisualSnapshot(@"experience.launch_ad",YES,2,snapshot)
           isEqual:NMFeatureStatusText(@"experience.launch_ad",YES,2)],@"nonvisual features unaffected");
    NSDictionary *finished=@{@"liveByFeature":metrics,@"preview":@{@"active":@NO,@"identifier":NMTabGlassID}};
    Check([NMFeatureStatusWithVisualSnapshot(NMTabGlassID,NO,2,finished) containsString:@"等待还原"],@"expired session no longer live");
}

static void CheckDiagnosticProjection(void) {
    NSUInteger count=0;
    NSDictionary *bits=NMVisualFeatureBits();
    for (NSUInteger mask=0;mask<64;mask++) {
        NSMutableDictionary *saved=[@{@"experience.popup_suppression":@YES,
                                        @"interface.runtime_observer":@NO} mutableCopy];
        for (NSString *key in bits) saved[key]=@((mask & [bits[key] unsignedIntegerValue])!=0);
        NSDictionary *before=[saved copy];
        for (NSString *target in bits) {
            NSDictionary *preview=@{@"active":@YES,@"identifier":target};
            NSDictionary *effective=NMEffectiveFeatureRequests(saved,preview);
            Check(effective.count==saved.count,@"request scope keeps the saved feature list");
            for (NSString *key in bits)
                Check([effective[key] boolValue]==[target isEqualToString:key],@"diagnostic projection isolates the visual target");
            Check([effective[@"experience.popup_suppression"] isEqual:@YES] &&
                  [effective[@"interface.runtime_observer"] isEqual:@NO],@"nonvisual requests retained");
            Check([saved isEqual:before],@"saved dictionary remains untouched");
            Check([NMEffectiveFeatureRequests(saved,@{@"active":@NO,@"identifier":target}) isEqual:before],
                  @"ended preview cannot affect current request scope");
            count++;
        }
        Check([NMEffectiveFeatureRequests(saved,@{@"active":@YES,@"identifier":@"unknown"}) isEqual:before],
              @"unrecognized target cannot suppress unrelated switches");
    }
    Check(count==384,@"all saved flag combinations and target projections");
    NSDictionary *none=@{NMTabGlassID:@NO,NMPlaybarGlassID:@NO};
    NSDictionary *single=NMEffectiveFeatureRequests(none,@{@"active":@YES,@"identifier":NMTabGlassID});
    Check([single[NMTabGlassID] isEqual:@YES] && [none[NMTabGlassID] isEqual:@NO],
          @"all-off baseline is separate from a live single-effect request");
}

int main(void) {
    @autoreleasepool {
        CheckEntryGuards();
        CheckLifetime();
        CheckEvidence();
        CheckInterruptedPreview();
        CheckPreviewMatrix();
        CheckStatusSeparation();
        CheckDiagnosticProjection();
        NSLog(@"Visual preview tests passed");
    }
    return 0;
}
