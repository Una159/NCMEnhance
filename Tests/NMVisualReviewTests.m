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
    NSString *role=(NMVisualScope(@"tab") & effect) ? @"tab" :
                   (NMVisualScope(@"playbar") & effect) ? @"playbar" : @"player";
    if (strength>0) {
        NMVisualDecision plan={NMVisualTrack,strength>1 ? effect : NMVisualNone};
        [session observeRole:role decision:plan installed:strength>2 ? effect : NMVisualNone];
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
    Check(retest.retest,@"Warn that switching scope will replace the last result for the same effect");
    Check(Mark(session,NMTabGlassID,@"lag") &&
          ![retest isCurrentForReview:session.reviewSnapshot verificationRecords:Approvals()],
          @"New finding invalidates an old start sheet even without approval changes");
    Check([session clearReviewsAtRevision:Revision(session)] && !session.targetClass &&
          ![session.reviewSnapshot.description containsString:@"Fixture"],
          @"Clear drops both local target names and review records");
}

int main(void) {
    @autoreleasepool {
        TestMatrix();
        TestStaleSheets();
        TestReport();
        TestScopedReport();
        NSLog(@"Visual review tests passed: %lu checks",(unsigned long)checks);
    }
    return 0;
}
