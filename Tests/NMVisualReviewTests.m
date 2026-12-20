#import <Foundation/Foundation.h>
#import "../Sources/Core/NMFeatureStatus.h"
#import "../Sources/Core/NMVisualPreview.h"
#import "../Sources/Core/NMVisualReview.h"
#include <stdlib.h>

static NSUInteger checks;

static void Check(BOOL condition, NSString *message) {
    checks++;
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}

static NSDictionary *Approvals(void) {
    static NSDictionary *records;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableDictionary *data=[NSMutableDictionary dictionary];
        NSDictionary *roles=@{@"FixtureTabBar":@"tab",@"FixturePlayBar":@"playbar",@"FixturePlayer":@"player"};
        for (NSString *name in roles) {
            NSString *role=roles[name];
            data[NMVisualRecordKey(name,role)]=@{@"class":name,@"role":role,@"approved":@YES,
                                               @"evidence":@"PRIVATE"};
        }
        records=[data copy];
    });
    return records;
}

static NSUInteger Revision(NMVisualPreviewSession *session) {
    return [[session reviewSnapshot][@"revision"] unsignedIntegerValue];
}

static NSDictionary *Entry(NMVisualPreviewSession *session, NSString *key) {
    return [session reviewSnapshot][@"records"][key];
}

static void Start(NMVisualPreviewSession *session, NSString *key) {
    Check([session beginIdentifier:key expectedGeneration:session.generation
              verificationRecords:Approvals() uptime:10],@"approved start");
    Check(!Entry(session,key),@"old result not displayed during retest");
}

static void Complete(NMVisualPreviewSession *session, NSUInteger strength,
                     BOOL interruption, NMVisualPreviewEnd reason) {
    NMVisualEffects effect=session.activeEffect;
    if (strength>0) {
        NMVisualDecision plan={NMVisualTrack,strength>1 ? effect : NMVisualNone};
        for (NSDictionary *target in Approvals().allValues) {
            if (NMVisualScope(target[@"role"]) & effect)
                [session observeClass:target[@"class"] role:target[@"role"] decision:plan
                            installed:strength>2 ? effect : NMVisualNone];
        }
    }
    if (interruption) [session recordInterruptionForEffects:effect];
    Check([session endGeneration:session.generation reason:reason
                  uptime:reason==NMVisualPreviewEndTimeout ? 70 : 17],@"expected completed trial");
}

static BOOL Mark(NMVisualPreviewSession *session, NSString *identifier, NSString *finding) {
    return [session recordFinding:finding forIdentifier:identifier
                      generation:[Entry(session,identifier)[@"generation"] unsignedIntegerValue]
                        revision:Revision(session)];
}

static void TestMatrix(void) {
    NSArray *keys=NMVisualReviewIdentifiers();
    Check(keys.count==6,@"six independent effects");
    Check([[NSSet setWithArray:keys] isEqual:[NSSet setWithArray:NMVisualFeatureBits().allKeys]],
          @"review scope exactly matches the visual registry");
    NSArray *reasons=@[@(NMVisualPreviewEndManual),@(NMVisualPreviewEndTimeout),
        @(NMVisualPreviewEndBackground),@(NMVisualPreviewEndSettings),@(NMVisualPreviewEndVerification)];
    NSArray *evidence=@[@"waiting",@"sizeBlocked",@"notMounted",@"mounted"];
    NSUInteger cases=0;
    for (NSString *key in keys) {
        for (NSUInteger strength=0;strength<4;strength++) {
            for (NSNumber *end in reasons) {
                for (NSNumber *lost in @[@NO,@YES]) {
                    @autoreleasepool {
                        NMVisualPreviewSession *session=[NMVisualPreviewSession new];
                        Start(session,key);
                        Check(!NMVisualFindingChoices([session snapshotAtUptime:11]).count,@"live preview not editable");
                        Check(![session clearReviewsAtRevision:Revision(session)],@"cannot clear a running trial");
                        NMVisualPreviewEnd reason=(NMVisualPreviewEnd)end.unsignedIntegerValue;
                        Complete(session,strength,lost.boolValue,reason);
                        NSDictionary *record=Entry(session,key);
                        Check([record[@"finding"] isEqual:NMVisualFindingPending],@"no automatic pass");
                        Check([record[@"evidence"] isEqual:evidence[strength]],@"retain exact evidence");
                        Check([record[@"interrupted"] isEqual:lost],@"independent interruption state");
                        BOOL eligible=strength==3 && !lost.boolValue &&
                            (reason==NMVisualPreviewEndManual || reason==NMVisualPreviewEndTimeout);
                        Check([NMVisualFindingChoices(record) containsObject:NMVisualFindingNormal]==eligible,
                              @"a positive verdict requires an uninterrupted mount");
                        Check(Mark(session,key,NMVisualFindingNormal)==eligible,@"model enforces UI rule");
                        for (NSString *finding in @[@"blank",@"touch",@"lag",@"layout",@"invisible"]) {
                            Check(Mark(session,key,finding),@"symptoms allowed even for a failed mount");
                            Check([Entry(session,key)[@"finding"] isEqual:finding],@"symptom round trip");
                            Check([NMVisualFindingTitle(finding) length]>0,@"localized finding");
                            Check([NMVisualReviewSummary([session reviewSnapshot]) containsString:@"异常 1"],
                                  @"a replacement does not double count issues");
                        }
                        Check(Mark(session,key,NMVisualFindingPending),@"undo just the human mark");
                        Check([record isEqual:Entry(session,key)],@"automatic evidence retained on undo");
                        Check(!Mark(session,key,@"unrecognized"),@"no free-form outcome");
                        Check(!Mark(session,key,NMVisualFindingPending),@"duplicate submission has no effect");
                        cases++;
                    }
                }
            }
        }
    }
    Check(cases==240,@"complete cross product of roles, evidence, end reasons and conflicts");
    NSLog(@"Visual review lifecycle matrix passed: %lu cases",(unsigned long)cases);
}

static void TestStaleSheets(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check(![session reviewSnapshot][@"records"][NMTabGlassID],@"fresh review");
    Check(![session clearReviewsAtRevision:0],@"empty action cannot change the token");
    Start(session,NMTabGlassID);
    Complete(session,3,NO,NMVisualPreviewEndManual);
    NSDictionary *copy=[session reviewSnapshot];
    NSUInteger revision=Revision(session),first=session.generation;
    NSMutableString *finding=[@"blank" mutableCopy];
    Check(Mark(session,NMTabGlassID,finding),@"first window reports white screen");
    [finding setString:@"normal"];
    Check([Entry(session,NMTabGlassID)[@"finding"] isEqual:@"blank"],@"copy caller choices");
    Check([copy[@"records"][NMTabGlassID][@"finding"] isEqual:NMVisualFindingPending],@"old snapshot immutable");
    Check(![session recordFinding:@"lag" forIdentifier:NMTabGlassID generation:first revision:revision],
          @"concurrent edit invalidates old sheet");
    Check(![session clearReviewsAtRevision:revision],@"stale delete cannot erase newer finding");
    Check(![session beginIdentifier:NMTabGlassID expectedGeneration:first verificationRecords:@{} uptime:10],
          @"rejected retest");
    Check([Entry(session,NMTabGlassID)[@"finding"] isEqual:@"blank"],@"failed admission preserves result");
    Start(session,NMPlaybarGlassID);
    Check(!Mark(session,NMTabGlassID,@"lag"),@"freeze decisions during another test");
    Check(!NMVisualReviewReport([session reviewSnapshot],@{},@{}),@"no partial report while running");
    Complete(session,3,NO,NMVisualPreviewEndManual);
    Check(![session recordFinding:@"touch" forIdentifier:NMPlaybarGlassID generation:first revision:Revision(session)],
          @"right revision, wrong test");
    Check(Mark(session,NMTabGlassID,@"touch"),@"earlier item can still be reviewed");
    Check(Mark(session,NMPlaybarGlassID,NMVisualFindingNormal),@"separate playbar result");
    Check([NMVisualReviewSummary([session reviewSnapshot]) isEqual:@"已预览 2/6 · 已核对 2 · 异常 1"],
          @"distinct manual verdicts");
    Start(session,NMTabGlassID);
    Complete(session,0,NO,NMVisualPreviewEndManual);
    Check(![session recordFinding:@"lag" forIdentifier:NMTabGlassID generation:first revision:Revision(session)],
          @"old generation cannot edit a retest");
    Check([Entry(session,NMPlaybarGlassID)[@"finding"] isEqual:NMVisualFindingNormal] &&
          [Entry(session,NMTabGlassID)[@"finding"] isEqual:NMVisualFindingPending],@"only retested item resets");
    Check(!Mark(session,@"experience.launch_ad",@"blank"),@"nonvisual item excluded");
    NSUInteger last=session.generation;
    Check([session clearReviewsAtRevision:Revision(session)],@"explicit clear");
    Check(![session snapshotAtUptime:50].count && ![[session reviewSnapshot][@"records"] count],
          @"both last result and rows removed");
    Check(![session beginIdentifier:NMTabGlassID expectedGeneration:last verificationRecords:Approvals() uptime:51],
          @"clear invalidates a pending start confirmation");
    Start(session,NMTabShadowID);
    Check(session.generation>last,@"fresh test works after clear without recycling IDs");
    Check(![[[NMVisualPreviewSession new] reviewSnapshot][@"records"] count],@"nothing survives a relaunch");
}

static void TestReport(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check(!NMVisualReviewReport([session reviewSnapshot],@{},@{}),@"empty summary is not shareable");
    Check([NMVisualElapsedText(@{@"elapsedSeconds":@0}) isEqual:@"不足 1 秒"],@"subsecond text");
    Check([NMVisualElapsedText(@{@"elapsedSeconds":@(-1)}) isEqual:@"时长未知"],@"invalid time not exported");
    for (NSUInteger round=0;round<40;round++) {
        @autoreleasepool {
            for (NSString *key in NMVisualReviewIdentifiers()) {
                Start(session,key);
                Complete(session,3,NO,NMVisualPreviewEndTimeout);
                Check(Mark(session,key,[key isEqual:NMTabGlassID] ? @"blank" : NMVisualFindingNormal),
                      @"latest per-effect verdict");
                Check([[session reviewSnapshot][@"records"] count]<=6,@"bounded storage over repeated tests");
            }
        }
    }
    NSDictionary *review=[session reviewSnapshot];
    Check([NSJSONSerialization isValidJSONObject:review],@"only scalar metadata");
    NSDictionary *environment=@{@"appVersion":@"10.2.1",@"appBuild":@"132",@"systemVersion":@"18.5",
        @"pluginBuild":@"88",@"commit":@"abcdef0123456789abcdef0123456789abcdef01",
        @"simulator":@YES,@"account":@"PRIVATE"};
    NSString *text=NMVisualReviewReport(review,@{NMTabGlassID:@"底栏玻璃"},environment);
    Check([text containsString:@"底栏玻璃：白屏"] && [text containsString:@"已预览 6/6 · 已核对 6 · 异常 1"],
          @"complete summary including manually identified issue");
    Check([text containsString:@"60 秒"] && [text containsString:@"已到时结束"] && [text containsString:@"曾挂载"],
          @"automatic signals separated from user observations");
    Check([text containsString:@"模拟器"] && [text containsString:@"构建 88 · abcdef012345"] &&
          [text containsString:@"客户端 10.2.1 (132) · iOS 18.5"],@"bounded version fields");
    Check(![text containsString:@"Fixture"] && ![text containsString:@"PRIVATE"] && text.length<900,
          @"no raw class or diagnostic data");
    NSMutableDictionary *forged=[review mutableCopy];
    NSMutableDictionary *records=[review[@"records"] mutableCopy];
    NSMutableDictionary *entry=[records[NMTabGlassID] mutableCopy];
    entry[@"finding"]=@"PRIVATE";
    entry[@"class"]=@"PRIVATE";
    records[NMTabGlassID]=entry;
    records[@"PRIVATE"]=entry;
    forged[@"records"]=records;
    NSDictionary *bad=@{@"appVersion":@"1.0\nPRIVATE",@"appBuild":@[@"PRIVATE"],@"commit":@"PRIVATE"};
    NSString *filtered=NMVisualReviewReport(forged,@{},bad);
    Check(![filtered containsString:@"PRIVATE"] && [filtered containsString:@"待核对"],@"unknown values not interpolated");
    entry[@"interrupted"]=@YES;
    entry[@"finding"]=NMVisualFindingNormal;
    Check([NMVisualReviewReport(forged,@{},bad) containsString:@"待核对"],@"conflict cannot masquerade as a pass");
}

static void TestScopedReport(void) {
    NMVisualPreviewSession *session=[NMVisualPreviewSession new];
    Check([session beginIdentifier:NMTabGlassID targetClass:@"FixtureTabBar" expectedGeneration:0
        verificationRecords:Approvals() uptime:10],@"Targeted review start");
    [session observeClass:@"FixtureTabBar" role:@"tab"
                 decision:(NMVisualDecision){NMVisualTrack,NMVisualTabGlass} installed:NMVisualTabGlass];
    Check([session endGeneration:1 reason:NMVisualPreviewEndManual uptime:13],@"Targeted review end");
    Check(Mark(session,NMTabGlassID,NMVisualFindingNormal),@"Matching target can be reviewed explicitly");
    NSDictionary *local=Entry(session,NMTabGlassID);
    Check([local[@"targetClass"] isEqual:@"FixtureTabBar"] && [local[@"singleClass"] isEqual:@YES],
          @"Only local records identify the exact component");
    NSString *report=NMVisualReviewReport(session.reviewSnapshot,@{NMTabGlassID:@"底栏玻璃"},@{});
    Check([report containsString:@"单类预览"] && [report containsString:@"底栏玻璃：显示与操作正常"] &&
          ![report containsString:@"Fixture"] && ![report containsString:@"PRIVATE"],
          @"Share scope without a raw class name or evidence text");
    NMVisualPreviewSelection *retest=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:session.reviewSnapshot verificationRecords:Approvals() observations:@[]];
    Check([[retest previousRecordForClass:@"FixtureTabBar"] isEqual:local] && ![retest replacementForClass:nil],
          @"Warn only for the chosen class, never for an unrelated group");
    Check(Mark(session,NMTabGlassID,@"lag") &&
          ![retest isCurrentForReview:session.reviewSnapshot verificationRecords:Approvals()],
          @"New finding invalidates an old start sheet even without approval changes");
    Check([session clearReviewsAtRevision:Revision(session)] && !session.targetClass &&
          ![session.reviewSnapshot.description containsString:@"Fixture"],
          @"Clear drops both local target names and review records");
}

static NSDictionary *TwoTabs(void) {
    NSMutableDictionary *approvals=[Approvals() mutableCopy];
    approvals[@"tab|OtherTabBar"]=@{@"class":@"OtherTabBar",@"role":@"tab",@"approved":@YES,@"evidence":@"PRIVATE"};
    return [approvals copy];
}

static NSDictionary *RunTab(NMVisualPreviewSession *session, NSString *target, NSArray *mounted) {
    Check([session beginIdentifier:NMTabGlassID targetClass:target expectedGeneration:session.generation
               verificationRecords:TwoTabs() uptime:100],@"Admit exact target or group");
    NMVisualDecision plan={NMVisualTrack,NMVisualTabGlass};
    for (NSString *name in mounted)
        [session observeClass:name role:@"tab" decision:plan installed:NMVisualTabGlass];
    Check([session endGeneration:session.generation reason:NMVisualPreviewEndManual uptime:111],
          @"Finish trial in the same generation");
    return Entry(session,NMTabGlassID);
}

static BOOL Edit(NMVisualPreviewSession *session, NSDictionary *entry, NSString *finding) {
    return [session recordFinding:finding forIdentifier:entry[@"identifier"]
                       generation:[entry[@"generation"] unsignedIntegerValue] revision:Revision(session)];
}

static void TestParallelRecords(void) {
    NMVisualPreviewSession *s=[NMVisualPreviewSession new];
    NSString *a=@"FixtureTabBar", *b=@"OtherTabBar";
    NSDictionary *first=RunTab(s,a,@[a]);
    Check(Edit(s,first,@"blank"),@"Report a white screen for A");
    NSDictionary *beforeB=s.reviewSnapshot;
    NMVisualPreviewSelection *choices=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:beforeB verificationRecords:TwoTabs() observations:@[]];
    Check([[[choices previousRecordForClass:a] objectForKey:@"finding"] isEqual:@"blank"] &&
          ![choices previousRecordForClass:b] && ![choices replacementForClass:b] &&
          ![choices replacementForClass:nil],@"A result is not a retest warning for B or the group");
    NSDictionary *second=RunTab(s,b,@[b]);
    Check(Edit(s,second,NMVisualFindingNormal),@"Mark B normal without changing A");
    NSDictionary *group=RunTab(s,nil,@[a,b]);
    Check([group[@"mountedCount"] isEqual:@2] && [group[@"targetCount"] isEqual:@2] &&
          !group[@"targetClass"] && !group[@"classNumber"],@"A group has independent coverage and no class number");

    NSDictionary *snapshot=s.reviewSnapshot;
    NSArray *entries=NMVisualReviewEntries(snapshot,NMTabGlassID);
    Check(entries.count==3 && [entries[0] isEqual:group] &&
          [entries[1][@"targetClass"] isEqual:b] && [entries[1][@"finding"] isEqual:NMVisualFindingNormal] &&
          [entries[2][@"targetClass"] isEqual:a] && [entries[2][@"finding"] isEqual:@"blank"],
          @"Three coexisting outcomes, newest first");
    Check([entries[1][@"classNumber"] isEqual:@2] && [entries[2][@"classNumber"] isEqual:@1],
          @"Display numbers do not depend on group results");
    Check([NMVisualReviewSummary(snapshot) isEqual:@"效果 1/6 · 记录 3 · 已核对 2 · 异常 1"],
          @"Separate effect coverage from number of tests and human reports");
    Check(NMVisualReviewEntries(beforeB,NMTabGlassID).count==1 &&
          ![choices isCurrentForReview:snapshot verificationRecords:TwoTabs()],@"Old chooser remains a snapshot");
    choices=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
        review:snapshot verificationRecords:TwoTabs() observations:@[]];
    Check([[choices previousRecordForClass:nil] isEqual:group] &&
          [[choices previousRecordForClass:b] isEqual:entries[1]] &&
          [[choices previousRecordForClass:a] isEqual:entries[2]],@"Exact retest warnings for all three scopes");

    NSUInteger oldRevision=Revision(s);
    Check(Edit(s,first,@"touch"),@"Earlier target can be edited even when group was tested last");
    Check(![s recordFinding:@"lag" forIdentifier:NMTabGlassID generation:[second[@"generation"] unsignedIntegerValue]
                   revision:oldRevision] && ![s clearReviewsAtRevision:oldRevision],
          @"Concurrent edits invalidate both a sibling sheet and a clear sheet");
    Check([Entry(s,NMTabGlassID) isEqual:group] &&
          [NMVisualReviewEntries(s.reviewSnapshot,NMTabGlassID)[2][@"finding"] isEqual:@"touch"] &&
          [entries[2][@"finding"] isEqual:@"blank"],@"Updating older record does not reorder, retarget or mutate a snapshot");
    Check(Edit(s,first,NMVisualFindingPending) && Edit(s,first,@"lag"),@"Undo and re-mark only the old target");

    NSDictionary *preflight=s.reviewSnapshot;
    Check(![s beginIdentifier:NMTabGlassID targetClass:b expectedGeneration:s.generation
          verificationRecords:Approvals() uptime:120] && [s.reviewSnapshot isEqual:preflight],
          @"Refused B retest kept all three scopes");
    Check([s beginIdentifier:NMTabGlassID targetClass:a expectedGeneration:s.generation
          verificationRecords:TwoTabs() uptime:120],@"Retest A");
    NSArray *during=NMVisualReviewEntries(s.reviewSnapshot,NMTabGlassID);
    Check(during.count==2 && [during.firstObject isEqual:group] && [during.lastObject isEqual:entries[1]] &&
          [s.reviewSnapshot[@"targetClass"] isEqual:a] && !Edit(s,second,@"layout") &&
          !NMVisualReviewReport(s.reviewSnapshot,@{},@{}),@"A alone is absent while running, editing and export frozen");
    Check([s endGeneration:s.generation reason:NMVisualPreviewEndBackground uptime:121],@"Background during retest");
    NSDictionary *newA=Entry(s,NMTabGlassID);
    Check([newA[@"classNumber"] isEqual:first[@"classNumber"]] &&
          [newA[@"finding"] isEqual:NMVisualFindingPending] && [newA[@"endReason"] isEqual:@"background"] &&
          !Edit(s,first,@"layout") && !Edit(s,newA,NMVisualFindingNormal),@"Stale generations fail despite stable numbering");
    Check(Edit(s,group,NMVisualFindingNormal) && Edit(s,second,@"lag"),@"Group and B still accept independent edits");
    NSDictionary *newGroup=RunTab(s,nil,@[b]);
    NSArray *last=NMVisualReviewEntries(s.reviewSnapshot,NMTabGlassID);
    Check(last.count==3 && [last.firstObject isEqual:newGroup] && [last[1] isEqual:newA] &&
          [last[2][@"finding"] isEqual:@"lag"] && !Edit(s,group,@"blank"),@"Group retest preserves both class results");
    Start(s,NMTabShadowID);
    Complete(s,3,NO,NMVisualPreviewEndManual);
    Check([NMVisualReviewEntries(s.reviewSnapshot,NMTabGlassID) isEqual:last] &&
          ![s recordFinding:@"touch" forIdentifier:NMTabShadowID generation:[second[@"generation"] unsignedIntegerValue]
                   revision:Revision(s)],@"An earlier glass trial cannot be written into a shadow row");
    Check([s clearReviewsAtRevision:Revision(s)] && ![s.reviewSnapshot[@"records"] count] && !s.reviewSnapshot[@"siblings"] &&
          !s.targetClass && ![s snapshotAtUptime:150].count,@"Clear releases last status and all older classes");
    Check([RunTab(s,b,@[b])[@"classNumber"] isEqual:@1] && !Edit(s,first,@"touch"),
          @"New numbering after clear never recycles the edit generation");
}

static NMVisualReviewList *Projection(NSDictionary *snapshot, NMVisualReviewFilter filter) {
    return [[NMVisualReviewList alloc] initWithReview:snapshot filter:filter];
}

static void TestFilteredSharing(void) {
    NMVisualPreviewSession *s=[NMVisualPreviewSession new];
    NSString *a=@"FixtureTabBar", *b=@"OtherTabBar";
    NSDictionary *first=RunTab(s,a,@[a]);
    Check(Edit(s,first,@"blank"),@"A is abnormal");
    NSDictionary *second=RunTab(s,b,@[b]);
    Check(Edit(s,second,NMVisualFindingNormal),@"B is normal");
    NSDictionary *group=RunTab(s,nil,@[b,b]);
    Check([group[@"missingClasses"] isEqual:@[a]] && [group[@"mountedCount"] isEqual:@1] &&
          !Edit(s,group,NMVisualFindingNormal),@"Two instances of B cannot complete a group");
    NSDictionary *review=s.reviewSnapshot;
    NMVisualReviewList *all=Projection(review,NMVisualReviewFilterAll);
    NMVisualReviewList *issues=Projection(review,NMVisualReviewFilterIssues);
    NMVisualReviewList *pending=Projection(review,NMVisualReviewFilterPending);
    Check(all.recordCount==3 && all.rows.count==8 &&
          [all.rows[1] isEqual:group] && [all.rows[0] count]==1,
          @"All shows three targets plus five untested placeholders");
    Check(issues.recordCount==1 && issues.rows.count==1 && [issues.rows.firstObject[@"targetClass"] isEqual:a] &&
          [issues.summary containsString:@"异常 1 条"],@"Only a user-reported issue counts as abnormal");
    Check(pending.recordCount==1 && [pending.rows isEqual:@[group]] && [pending.summary containsString:@"待核对 1 条"],
          @"Only completed, unmarked results in pending");
    NSDictionary *titles=@{NMTabGlassID:@"底栏玻璃",NMPlaybarGlassID:@"PRIVATE"};
    NSString *full=[all reportWithTitles:titles environment:@{}];
    NSString *bad=[issues reportWithTitles:titles environment:@{}];
    NSString *open=[pending reportWithTitles:titles environment:@{}];
    Check([full containsString:@"单类预览 #1"] && [full containsString:@"单类预览 #2"] &&
          [full containsString:@"1/2 类曾挂载"] && [full containsString:@"显示与操作正常"] &&
          [full isEqual:NMVisualReviewReport(review,titles,@{})],@"Full exported summary distinguishes anonymous targets");
    Check([bad containsString:@"底栏玻璃：白屏"] && [bad containsString:@"单类预览 #1"] &&
          ![bad containsString:@"单类预览 #2"] && ![bad containsString:@"1/2 类"] && ![bad containsString:@"显示与操作正常"],
          @"Sharing issues never includes a pending or normal trial");
    Check([open containsString:@"底栏玻璃：待核对"] && [open containsString:@"1/2 类曾挂载"] &&
          ![open containsString:@"#1"] && ![open containsString:@"#2"] && ![open containsString:@"白屏"],
          @"Sharing pending trials excludes both class verdicts");
    for (NSString *text in @[full,bad,open]) {
        for (NSString *secret in @[@"Fixture",@"Other",@"PRIVATE",@"targetClass",@"missingClasses",@"generation"])
            Check(![text containsString:secret],@"Runtime identities, untested titles and internal keys are private");
    }
    Check(Edit(s,group,@"touch") && Edit(s,first,NMVisualFindingPending),@"Swap pending and abnormal");
    Check([[issues reportWithTitles:titles environment:@{}] isEqual:bad] &&
          [[pending reportWithTitles:titles environment:@{}] isEqual:open],
          @"Presentation snapshots are immutable while another page edits results");
    Check([Projection(s.reviewSnapshot,NMVisualReviewFilterIssues).rows.firstObject[@"finding"] isEqual:@"touch"] &&
          [Projection(s.reviewSnapshot,NMVisualReviewFilterPending).rows.firstObject[@"classNumber"] isEqual:@1],
          @"A new projection sees the moved records");
    Check(Edit(s,group,NMVisualFindingPending),@"Remove only remaining symptom");
    NMVisualReviewList *empty=Projection(s.reviewSnapshot,NMVisualReviewFilterIssues);
    Check(!empty.recordCount && !empty.rows.count && ![empty reportWithTitles:titles environment:@{}],
          @"Empty filtered view never falls back to sharing everything");
    Check(!Projection(s.reviewSnapshot,(NMVisualReviewFilter)99),@"Invalid filters never default to full data");
    Check([s beginIdentifier:NMTabGlassID targetClass:a expectedGeneration:s.generation
         verificationRecords:TwoTabs() uptime:115],@"Start filtered share freeze");
    for (NSUInteger i=0;i<=NMVisualReviewFilterIssues;i++) {
        NMVisualReviewList *live=Projection(s.reviewSnapshot,(NMVisualReviewFilter)i);
        Check(![live reportWithTitles:titles environment:@{}],@"No filter can share in mid-preview");
    }
}

static void TestMalformedSiblings(void) {
    NMVisualPreviewSession *s=[NMVisualPreviewSession new];
    NSDictionary *first=RunTab(s,@"FixtureTabBar",@[@"FixtureTabBar"]);
    NSDictionary *second=RunTab(s,@"OtherTabBar",@[@"OtherTabBar"]);
    NSDictionary *group=RunTab(s,nil,@[@"FixtureTabBar"]);
    NSMutableDictionary *wrong=[second mutableCopy];
    wrong[@"targetClass"]=@"PRIVATEPlayBar";
    NSMutableDictionary *forged=[first mutableCopy];
    forged[@"finding"]=@"PRIVATE";
    forged[@"classNumber"]=@"PRIVATE";
    NSMutableDictionary *latest=[group mutableCopy];
    latest[@"finding"]=NMVisualFindingNormal;
    latest[@"missingClasses"]=@[@"PRIVATE"];
    NSDictionary *review=@{@"running":@NO,@"records":@{NMTabGlassID:latest},
        @"siblings":@{NMTabGlassID:@[NSNull.null,wrong,group,second,second,forged,first],@"PRIVATE":@[first]}};
    NMVisualReviewList *list=Projection(review,NMVisualReviewFilterPending);
    NSString *text=[list reportWithTitles:@{} environment:@{}];
    Check(list.recordCount==3 && ![text containsString:@"PRIVATE"] && ![text containsString:@"正常"] &&
          [text containsString:@"1/2 类曾挂载"],@"Unknown, duplicate and ineligible records cannot forge a verdict");
    Check(!NMVisualReviewEntries(@{@"records":@[],@"siblings":@{}},NMTabGlassID).count &&
          !NMVisualReviewEntries(review,@"PRIVATE").count &&
          !NMVisualReviewEntries(@{@"records":@{},@"siblings":review[@"siblings"]},NMTabGlassID).count,
          @"Ignore bad storage types, unregistered IDs and orphans");
    for (id invalid in @[@0,@(-1),@0.5,@3,@"PRIVATE",NSNull.null]) {
        NSMutableDictionary *item=[group mutableCopy];
        item[@"mountedCount"]=invalid;
        Check(![NMVisualFindingChoices(item) containsObject:NMVisualFindingNormal],
              @"Missing, fractional or out-of-range coverage is never a complete pass");
    }
}

static void TestRetention(void) {
    NMVisualPreviewSession *s=[NMVisualPreviewSession new];
    NSDictionary *group=RunTab(s,nil,@[@"FixtureTabBar",@"OtherTabBar"]);
    NSUInteger limit=NMVisualReviewClassLimit;
    Check(limit==120,@"One observation round plus independent group retention");
    for (NSUInteger i=0;i<limit+2;i++) {
        @autoreleasepool {
            NSString *name=[NSString stringWithFormat:@"TestTabBar%lu",(unsigned long)i];
            NSDictionary *records=@{NMVisualRecordKey(name,@"tab"):@{@"class":name,@"role":@"tab",@"approved":@YES}};
            NMVisualPreviewSelection *choice=[[NMVisualPreviewSelection alloc] initWithIdentifier:NMTabGlassID
                review:s.reviewSnapshot verificationRecords:records observations:@[]];
            Check(![choice previousRecordForClass:name],@"New class never inherits an older verdict");
            NSDictionary *oldest=[choice replacementForClass:name];
            if (i<limit) Check(!oldest,@"No unnecessary replacement under capacity");
            else {
                NSString *expected=[NSString stringWithFormat:@"TestTabBar%lu",(unsigned long)(i-limit)];
                Check([oldest[@"targetClass"] isEqual:expected],@"Warn about the oldest single result, never evict the group");
                NSDictionary *before=s.reviewSnapshot;
                Check(![s beginIdentifier:NMTabGlassID targetClass:name expectedGeneration:s.generation
                     verificationRecords:@{} uptime:20] && [s.reviewSnapshot isEqual:before],
                     @"Capacity pressure cannot discard a result on failed admission");
            }
            Check([s beginIdentifier:NMTabGlassID targetClass:name expectedGeneration:s.generation
                 verificationRecords:records uptime:20] && [s endGeneration:s.generation reason:NMVisualPreviewEndManual uptime:21],
                 @"Test at capacity");
            NSArray *entries=NMVisualReviewEntries(s.reviewSnapshot,NMTabGlassID);
            Check(entries.count==MIN(i+1,limit)+1 && [entries.lastObject isEqual:group] &&
                  [entries.firstObject[@"classNumber"] unsignedIntegerValue]==i+1,
                  @"Bounded storage retains group and never reuses an evicted number");
            if (oldest) Check(![entries containsObject:oldest] && !Edit(s,oldest,@"lag"),
                             @"Replaced item cannot affect the new class");
        }
    }
    Check([NSJSONSerialization isValidJSONObject:s.reviewSnapshot],@"No view, live index or non-JSON state in the book");
    Check([s clearReviewsAtRevision:Revision(s)] && ![s.reviewSnapshot.description containsString:@"TestTabBar"],
          @"Clear also drops all scoped records at capacity");
}

int main(void) {
    @autoreleasepool {
        TestMatrix();
        TestStaleSheets();
        TestReport();
        TestScopedReport();
        TestParallelRecords();
        TestFilteredSharing();
        TestMalformedSiblings();
        TestRetention();
        NSLog(@"Visual review tests passed: %lu checks",(unsigned long)checks);
    }
    return 0;
}
