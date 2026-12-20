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
                    NMVisualDecision sibling=NMVisualResolveForPreviewTarget(role,nil,YES,YES,saved,temporary,NO,w,h);
                    Check(!sibling.effects && sibling.disposition==original.disposition,
                          @"A non-target sibling stays reversible but cannot show even an identical saved effect");
                    NMVisualDecision selected=NMVisualResolveForPreviewTarget(role,nil,YES,YES,saved,temporary,YES,w,h);
                    Check(selected.disposition==current.disposition && selected.effects==current.effects,
                          @"Chosen class preserves the legacy size, scope and membership checks");
                    NMVisualDecision after=NMVisualResolveForPreviewTarget(role,nil,YES,YES,saved,NMVisualNone,NO,w,h);
                    Check(after.disposition==original.disposition && after.effects==original.effects,
                          @"No sticky class filter after the preview ends");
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

static void CheckChoiceIdentity(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    NSDictionary *empty=session.reviewSnapshot;
    NSMutableDictionary *records=[Approvals() mutableCopy];
    NMVisualPreviewSelection *single=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:empty verificationRecords:records observations:@[]];
    Check(single.targets.count==1 && [single offersClass:@"FixtureTabBar"] && ![single offersClass:nil],
          @"Single approval is pinned, with no group fallback");
    for (id name in @[@"",NSNull.null,@1,@"FixturePlayBar",@"FixturePlayer",@"fixturetabbar",@"OtherTabBar"]) {
        Check(![single offersClass:name],@"Only the exact matching approval is offered");
        Check(![session beginIdentifier:NMTabGlassID targetClass:name expectedGeneration:0
            verificationRecords:records uptime:1],@"Invalid target cannot broaden into a group");
    }
    Check(!session.running && !session.generation,@"Rejected choices leave the session untouched");

    [records addEntriesFromDictionary:Record(@"ElsewherePlayBar",@"playbar",YES)];
    Check([single isCurrentForReview:empty verificationRecords:records],@"Unrelated approvals do not block tab tests");
    [records addEntriesFromDictionary:Record(@"OtherTabBar",@"tab",YES)];
    [records addEntriesFromDictionary:Record(@"DeclinedTabBar",@"tab",NO)];
    [records addEntriesFromDictionary:Record(@"WrongPlayBar",@"tab",YES)];
    Check(![single isCurrentForReview:empty verificationRecords:records],@"Changed membership invalidates old sheet");
    NMVisualPreviewSelection *both=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:empty verificationRecords:records observations:@[]];
    Check([both offersClass:nil] && [both offersClass:@"FixtureTabBar"] && [both offersClass:@"OtherTabBar"] &&
          ![both offersClass:@"DeclinedTabBar"] && ![both offersClass:@"WrongPlayBar"],
          @"A group is explicit and only exact approved names can be selected");
    Check([both.targets[0][@"class"] isEqual:@"FixtureTabBar"] && [both.targets[1][@"class"] isEqual:@"OtherTabBar"],
          @"Class order is stable even with detached views");
    Check(![both isCurrentForReview:@{@"revision":@1,@"generation":@0,@"running":@NO} verificationRecords:records] &&
          ![both isCurrentForReview:@{@"revision":@0,@"generation":@1,@"running":@NO} verificationRecords:records] &&
          ![both isCurrentForReview:@{@"revision":@0,@"generation":@0,@"running":@YES} verificationRecords:records],
          @"Review edits, another generation and running trials all invalidate confirmation");
    NSMutableDictionary *same=[records[@"tab|OtherTabBar"] mutableCopy];
    same[@"updatedAt"]=@400;
    records[@"tab|OtherTabBar"]=same;
    Check(![both isCurrentForReview:empty verificationRecords:records],@"Reapproval invalidates an older class list");
    NMVisualPreviewSelection *later=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:empty verificationRecords:records observations:@[]];
    same[@"updatedAt"]=@401;
    Check(![later isCurrentForReview:empty verificationRecords:records],@"Mutable inputs cannot rewrite a frozen choice");
    Check(![[NMVisualPreviewSelection alloc] initWithIdentifier:@"interface.runtime_observer" review:empty
        verificationRecords:records observations:@[]],@"Nonvisual feature has no picker");
    Check(![[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID review:empty
        verificationRecords:Record(@"FixturePlayBar",@"playbar",YES) observations:@[]],@"No empty or wrong-role picker");
    Check(![[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID review:@{}
        verificationRecords:records observations:@[]],@"A missing review epoch is not generation zero");
}

static void CheckTargetMetrics(void) {
    NSDictionary *roles=@{@"FixtureTabBar":@"tab",@"OtherTabBar":@"tab",@"LastTabBar":@"tab",
                          @"FixturePlayBar":@"playbar",@"FixturePlayback":@"playback"};
    NSArray *samples=@[
        @{@"class":@"FixtureTabBar",@"width":@110,@"height":@84,@"installed":@0,@"paused":@0},
        @{@"class":@"FixtureTabBar",@"width":@440,@"height":@84,@"installed":@(NMVisualTabGlass),@"paused":@0},
        @{@"class":@"OtherTabBar",@"width":@400,@"height":@72,@"installed":@(NMVisualTabGlass),@"paused":@(NMVisualTabGlass)},
        @{@"class":@"NotApprovedTabBar",@"width":@440,@"height":@80,@"installed":@(NMVisualTabGlass)},
        @{@"class":@"FixturePlayBar",@"width":@320,@"height":@56,@"installed":@(NMVisualPlaybarGlass)}
    ];
    NSArray<NSDictionary *> *rows=NMVisualTargetRows(roles,samples,NMTabGlassID);
    Check(rows.count==3 && [rows[0][@"class"] isEqual:@"FixtureTabBar"] && [rows[2][@"class"] isEqual:@"OtherTabBar"],
          @"Chooser excludes unapproved and out-of-scope classes");
    Check([rows[0][@"metrics"] isEqual:@{@"approvedClasses":@1,@"attached":@2,@"sizeBlocked":@1,@"mounted":@1,@"paused":@0}],
          @"Same class covers all its instances, without including sibling classes");
    Check([rows[1][@"metrics"][@"attached"] isEqual:@0] && [rows[2][@"metrics"][@"paused"] isEqual:@1] &&
          [rows[2][@"metrics"][@"mounted"] isEqual:@0],@"Detached, paused and mounted are different states");
    Check(NMVisualTargetRows(@{@"UITableView":@"tab",@"FixturePlayBar":@"tab"},samples,NMTabGlassID).count==0,
          @"A corrupt role map cannot create a selectable row");
    Check(!NMVisualTargetRows(roles,samples,@"unknown").count,@"Unknown effect never means all classes");
    for (NSDictionary *row in rows) {
        Check(row.count==3 && !row[@"view"] && !row[@"width"] && !row[@"height"] &&
              [NSJSONSerialization isValidJSONObject:row],@"No view or raw geometry in chooser state");
        NSDictionary *scoped=NMVisualLiveMetricsForPreview(roles,samples,NMTabGlassID,row[@"class"]);
        Check([scoped[NMTabGlassID] isEqual:row[@"metrics"]],@"Preview applies exactly the chosen metric denominator");
        Check([scoped[NMTabShadowID][@"approvedClasses"] isEqual:@3] &&
              [scoped[NMPlaybarGlassID][@"mounted"] isEqual:@1],@"Unrelated saved feature scope unchanged");
    }
    NSDictionary *gone=NMVisualLiveMetricsForPreview(roles,samples,NMTabGlassID,@"RevokedTabBar");
    Check([gone[NMTabGlassID][@"approvedClasses"] isEqual:@0] && [gone[NMTabGlassID][@"attached"] isEqual:@0],
          @"Missing target cannot signal another class as connected");
    NSDictionary *broad=NMVisualLiveMetrics(roles,samples);
    Check([broad[NMTabGlassID][@"attached"] isEqual:@3] &&
          [broad isEqual:NMVisualLiveMetricsForPreview(roles,samples,NMTabGlassID,nil)],@"Group counts preserved");
}

static void CheckExactClassEvidence(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    NSMutableDictionary *records=[Approvals() mutableCopy];
    [records addEntriesFromDictionary:Record(@"SiblingTabBar",@"tab",YES)];
    NSMutableString *choice=[@"FixtureTabBar" mutableCopy];
    Check([session beginIdentifier:NMTabGlassID targetClass:choice expectedGeneration:0
        verificationRecords:records uptime:10],@"Chosen class starts");
    [choice appendString:@"Changed"];
    Check([session includesClass:@"FixtureTabBar"] && ![session includesClass:@"SiblingTabBar"] &&
          ![session includesClass:nil],@"Exact scope is copied and does not follow a mutable argument");
    NMVisualDecision mounted={NMVisualTrack,NMVisualTabGlass};
    [session observeRole:@"tab" decision:mounted installed:NMVisualTabGlass];
    [session observeClass:@"SiblingTabBar" role:@"tab" decision:mounted installed:NMVisualTabGlass];
    [session recordInterruptionForEffects:NMVisualTabGlass];
    [session recordInterruptionForClass:@"SiblingTabBar" effects:NMVisualTabGlass];
    NSDictionary *waiting=[session snapshotAtUptime:11];
    Check(!session.didMount && ![waiting[@"interrupted"] boolValue] &&
          [waiting[@"evidence"] isEqual:@"waiting"],@"No unnamed or sibling evidence on a class-scoped preview");
    [session observeClass:@"FixtureTabBar" role:@"tab" decision:mounted installed:NMVisualTabGlass];
    [session recordInterruptionForClass:@"FixtureTabBar" effects:NMVisualTabGlass];
    Check(session.didMount && [[session snapshotAtUptime:12][@"interrupted"] boolValue],@"Matching class supplies evidence");
    Check([[session reviewSnapshot][@"targetClass"] isEqual:@"FixtureTabBar"] &&
          [waiting[@"singleClass"] isEqual:@YES] && !waiting[@"targetClass"] &&
          ![waiting.description containsString:@"Fixture"],@"Class name only in the local review");
    Check([session endGeneration:1 reason:NMVisualPreviewEndManual uptime:17],@"Scoped preview finished");
    NSDictionary *review=session.reviewSnapshot;
    Check(![session includesClass:@"FixtureTabBar"] && !review[@"targetClass"] &&
          [review[@"records"][NMTabGlassID][@"targetClass"] isEqual:@"FixtureTabBar"],
          @"Only the finished local record keeps the previous target");
    [records addEntriesFromDictionary:Record(@"FixtureTabBar",@"tab",NO)];
    Check(![session beginIdentifier:NMTabGlassID targetClass:@"FixtureTabBar" expectedGeneration:1
        verificationRecords:records uptime:20] && [session.reviewSnapshot isEqual:review],
        @"Revoked class cannot borrow its sibling's approval or destroy the last result");
    Check([session beginIdentifier:NMTabGlassID expectedGeneration:1 verificationRecords:records uptime:20] &&
          [session includesClass:@"SiblingTabBar"] && !session.targetClass,@"Group retest clears exact targeting");
    Check([session endGeneration:2 reason:NMVisualPreviewEndTimeout uptime:80] &&
          !session.reviewSnapshot[@"records"][NMTabGlassID][@"targetClass"],@"No inherited target label");
    NSLog(@"Exact component preview passed: choices, stale claims, telemetry and class isolation");
}

int main(void) {
    @autoreleasepool {
        CheckEntryGuards();
        CheckChoiceIdentity();
        CheckTargetMetrics();
        CheckExactClassEvidence();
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
