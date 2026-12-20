#import "NMVisualPreview.h"
#import "NMVisualReview.h"
#import "NMFeatureStatus.h"

const NSTimeInterval NMVisualPreviewDuration=60.0;

typedef NS_ENUM(NSUInteger, NMPreviewEvidence) {
    NMPreviewWaiting,
    NMPreviewSizeBlocked,
    NMPreviewNotMounted,
    NMPreviewMounted,
};

static BOOL NMPreviewIsSingleEffect(NMVisualEffects value) {
    const NMVisualEffects allowed=NMVisualCorners | NMVisualGlassMask | NMVisualShadowMask | NMVisualSoftening;
    return value && !(value & ~allowed) && !(value & (value-1));
}

NMVisualDecision NMVisualResolveForPreviewTarget(NSString *role, NSString *previousRole,
    BOOL attached, BOOL approved, NMVisualEffects saved, NMVisualEffects preview, BOOL targeted,
    double width, double height) {
    if (!NMPreviewIsSingleEffect(preview))
        return NMVisualResolve(role,previousRole,attached,approved,saved,width,height);
    NMVisualEffects allowed=targeted ? preview : NMVisualNone;
    NMVisualDecision decision=NMVisualResolve(role,previousRole,attached,approved,
                                               saved | allowed,width,height);
    decision.effects &= allowed;
    return decision;
}

NMVisualDecision NMVisualResolveWithPreview(NSString *role, NSString *previousRole,
    BOOL attached, BOOL approved, NMVisualEffects saved, NMVisualEffects preview,
    double width, double height) {
    return NMVisualResolveForPreviewTarget(role,previousRole,attached,approved,saved,preview,YES,width,height);
}

// Compare exact entries, not only the final boolean. Revoking and approving
// the same class while a confirmation is open must invalidate that sheet.
// Unrelated roles do not affect the choices shown for this effect.
static NSDictionary *NMEligibleRecords(NSString *identifier, NSDictionary *records) {
    NMVisualEffects effect=(NMVisualEffects)NMVisualFeatureBits()[identifier].unsignedIntegerValue;
    NSDictionary *roles=NMVisualApprovedRoles(records);
    NSMutableDictionary *eligible=[NSMutableDictionary dictionary];
    for (NSString *name in roles) {
        NSString *role=roles[name];
        if (!(NMVisualScope(role) & effect)) continue;
        NSString *key=NMVisualRecordKey(name,role);
        eligible[key]=[records[key] copy];
    }
    return [eligible copy];
}

// Both the confirmation and the successful start use this policy. Lists
// are ordered by trial start, never by the time someone edited a finding.
static NSDictionary *NMReplacement(NSArray<NSDictionary *> *entries, NSString *targetClass) {
    NSUInteger classes=0;
    NSDictionary *oldest=nil;
    for (NSDictionary *entry in entries) {
        NSString *name=entry[@"targetClass"];
        if (targetClass ? [targetClass isEqual:name] : !name) return entry;
        if (name) { classes++; oldest=entry; }
    }
    return targetClass && classes>=NMVisualReviewClassLimit ? oldest : nil;
}

@implementation NMVisualPreviewSelection {
    NSDictionary *_approvals;
    NSNumber *_revision;
    NSArray<NSDictionary *> *_entries;
}

- (instancetype)initWithIdentifier:(NSString *)identifier
                            review:(NSDictionary *)review
               verificationRecords:(NSDictionary *)records
                      observations:(NSArray<NSDictionary *> *)observations {
    self=[super init];
    if (!self || ![identifier isKindOfClass:NSString.class] || !NMVisualFeatureBits()[identifier] ||
        ![review isKindOfClass:NSDictionary.class] || ![review[@"running"] isEqual:@NO] ||
        ![review[@"revision"] isKindOfClass:NSNumber.class] ||
        ![review[@"generation"] isKindOfClass:NSNumber.class] ||
        ![review[@"records"] isKindOfClass:NSDictionary.class]) return nil;
    _identifier=[identifier copy];
    _generation=[review[@"generation"] unsignedIntegerValue];
    _revision=review[@"revision"];
    _entries=NMVisualReviewEntries(review,identifier);
    _approvals=NMEligibleRecords(identifier,records);
    _targets=NMVisualTargetRows(NMVisualApprovedRoles(_approvals),observations,identifier);
    return _targets.count ? self : nil;
}

- (BOOL)offersClass:(NSString *)targetClass {
    if (!targetClass) return self.targets.count>1;
    NSString *role=NMVisualRoleForClassName(targetClass);
    return role && _approvals[NMVisualRecordKey(targetClass,role)]!=nil;
}

- (NSDictionary *)replacementForClass:(NSString *)targetClass {
    return [self offersClass:targetClass] ? NMReplacement(_entries,targetClass) : nil;
}

- (NSDictionary *)previousRecordForClass:(NSString *)targetClass {
    NSDictionary *candidate=[self replacementForClass:targetClass];
    if (targetClass && ![candidate[@"targetClass"] isEqual:targetClass]) return nil;
    return candidate;
}

- (BOOL)isCurrentForReview:(NSDictionary *)review verificationRecords:(NSDictionary *)records {
    return self.targets.count && [review isKindOfClass:NSDictionary.class] &&
           [review[@"running"] isEqual:@NO] && [_revision isEqual:review[@"revision"]] &&
           [review[@"generation"] isEqual:@(self.generation)] &&
           [_approvals isEqual:NMEligibleRecords(self.identifier,records)];
}
@end

static NSString *NMPreviewReasonKey(NMVisualPreviewEnd reason) {
    switch (reason) {
        case NMVisualPreviewEndManual: return @"manual";
        case NMVisualPreviewEndTimeout: return @"timeout";
        case NMVisualPreviewEndBackground: return @"background";
        case NMVisualPreviewEndSettings: return @"settings";
        case NMVisualPreviewEndVerification: return @"verification";
    }
    return nil;
}

@interface NMVisualPreviewSession ()
@property(nonatomic,readwrite) NSUInteger generation;
@property(nonatomic,readwrite) BOOL running;
@property(nonatomic,readwrite) NMVisualEffects activeEffect;
@property(nonatomic,copy) NSString *identifier;
@property(nonatomic,copy,readwrite) NSString *targetClass;
@property(nonatomic,copy) NSString *endReason;
@property(nonatomic) NSTimeInterval started;
@property(nonatomic) NSTimeInterval elapsed;
@property(nonatomic) NMPreviewEvidence evidence;
@property(nonatomic) BOOL interrupted;
@property(nonatomic) NSUInteger reviewRevision;
@property(nonatomic,copy) NSDictionary<NSString *,NSArray<NSDictionary *> *> *entriesByEffect;
@property(nonatomic) NSUInteger nextClassNumber;
@property(nonatomic) NSUInteger classNumber;
@property(nonatomic,copy) NSDictionary<NSString *,NSString *> *targetRoles;
@property(nonatomic,strong) NSMutableSet<NSString *> *mountedClasses;
@property(nonatomic) NSUInteger targetCount;
@property(nonatomic) NSUInteger mountedCount;
@end

@implementation NMVisualPreviewSession
// The arrays and records published in previous snapshots are immutable.
// Copy just the affected array plus the small, six-key outer dictionary.
- (void)setEntries:(NSArray<NSDictionary *> *)entries forEffect:(NSString *)identifier {
    NSMutableDictionary *index=[NSMutableDictionary dictionaryWithDictionary:self.entriesByEffect ?: @{}];
    if (entries.count) index[identifier]=[entries copy];
    else [index removeObjectForKey:identifier];
    self.entriesByEffect=index;
}

- (BOOL)beginIdentifier:(NSString *)identifier
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now {
    return [self beginIdentifier:identifier targetClass:nil expectedGeneration:generation
             verificationRecords:records uptime:now];
}

- (BOOL)beginIdentifier:(NSString *)identifier
            targetClass:(NSString *)targetClass
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now {
    if (self.running || self.generation!=generation || !isfinite(now) || now<0 ||
        ![identifier isKindOfClass:NSString.class] || !identifier.length) return NO;
    NMVisualEffects effect=(NMVisualEffects)[NMVisualFeatureBits()[identifier] unsignedIntegerValue];
    if (!NMPreviewIsSingleEffect(effect)) return NO;

    // A stale action sheet or an unrelated approval cannot grant access.
    if (targetClass && ![targetClass isKindOfClass:NSString.class]) return NO;
    NSDictionary *roles=NMVisualApprovedRoles(records);
    NSMutableDictionary *targets=[NSMutableDictionary dictionary];
    for (NSString *name in roles) {
        if (targetClass && ![targetClass isEqual:name]) continue;
        if (NMVisualScope(roles[name]) & effect) targets[name]=roles[name];
    }
    if (!targets.count) return NO;

    // Preserve other scopes, including an earlier group test. A rejected
    // start must not erase work or consume a display number.
    NSArray *entries=self.entriesByEffect[identifier];
    NSDictionary *replaced=NMReplacement(entries,targetClass);
    if (replaced) {
        NSMutableArray *remaining=[entries mutableCopy];
        [remaining removeObjectIdenticalTo:replaced];
        [self setEntries:remaining forEffect:identifier];
    }
    self.classNumber=0;
    if (targetClass) {
        if ([replaced[@"targetClass"] isEqual:targetClass]) self.classNumber=[replaced[@"classNumber"] unsignedIntegerValue];
        else self.classNumber=++_nextClassNumber;
    }
    self.targetRoles=targets;
    self.targetCount=targets.count;
    self.mountedClasses=[NSMutableSet setWithCapacity:targets.count];
    self.mountedCount=0;
    self.reviewRevision++;
    self.generation++;
    self.identifier=identifier;
    self.targetClass=targetClass;
    self.activeEffect=effect;
    self.started=now;
    self.elapsed=0;
    self.endReason=nil;
    self.evidence=NMPreviewWaiting;
    self.interrupted=NO;
    self.running=YES;
    return YES;
}

- (BOOL)includesClass:(NSString *)name {
    return self.running && [name isKindOfClass:NSString.class] && self.targetRoles[name]!=nil;
}

- (BOOL)mustExpireAtUptime:(NSTimeInterval)now {
    return self.running && (!isfinite(now) || now<self.started ||
                            now-self.started>=NMVisualPreviewDuration);
}

- (BOOL)endGeneration:(NSUInteger)generation
               reason:(NMVisualPreviewEnd)reason
               uptime:(NSTimeInterval)now {
    if (!self.running || generation!=self.generation || !NMPreviewReasonKey(reason)) return NO;
    BOOL expired=[self mustExpireAtUptime:now];
    if (!expired && reason==NMVisualPreviewEndTimeout) return NO;
    self.elapsed=expired ? NMVisualPreviewDuration : now-self.started;
    self.endReason=NMPreviewReasonKey(expired ? NMVisualPreviewEndTimeout : reason);
    self.activeEffect=NMVisualNone;
    self.running=NO;
    NSMutableDictionary *entry=[[self snapshotAtUptime:now] mutableCopy];
    entry[@"finding"]=NMVisualFindingPending;
    if (self.targetClass) {
        entry[@"targetClass"]=self.targetClass;
        entry[@"classNumber"]=@(self.classNumber);
    } else if (self.targetCount>1 && !self.allTargetsMounted) {
        // Local hints for the next individual test. Bound both the saved
        // list and the number of names rendered in an action sheet.
        NSMutableArray *missing=[NSMutableArray array];
        for (NSString *name in [self.targetRoles.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            if (![self.mountedClasses containsObject:name]) [missing addObject:name];
            if (missing.count==3) break;
        }
        entry[@"missingClasses"]=[missing copy];
    }
    NSMutableArray *entries=[NSMutableArray arrayWithArray:self.entriesByEffect[self.identifier] ?: @[]];
    [entries insertObject:[entry copy] atIndex:0];
    [self setEntries:entries forEffect:self.identifier];
    // No approval dictionaries, live sets or views survive completion.
    self.targetRoles=nil;
    self.mountedClasses=nil;
    self.reviewRevision++;
    return YES;
}

- (NSDictionary *)reviewSnapshot {
    NSMutableDictionary *latest=[NSMutableDictionary dictionary];
    NSMutableDictionary *siblings=[NSMutableDictionary dictionary];
    for (NSString *key in self.entriesByEffect) {
        NSArray *entries=self.entriesByEffect[key];
        latest[key]=entries.firstObject;
        if (entries.count>1) siblings[key]=[entries subarrayWithRange:NSMakeRange(1,entries.count-1)];
    }
    NSMutableDictionary *review=[@{@"revision":@(self.reviewRevision),@"generation":@(self.generation),
                                    @"running":@(self.running),@"records":[latest copy]} mutableCopy];
    if (siblings.count) review[@"siblings"]=[siblings copy];
    if (self.running && self.targetClass) review[@"targetClass"]=self.targetClass;
    return [review copy];
}

- (BOOL)recordFinding:(NSString *)finding
        forIdentifier:(NSString *)identifier
           generation:(NSUInteger)generation
             revision:(NSUInteger)revision {
    if (self.running || self.reviewRevision!=revision || !generation ||
        ![identifier isKindOfClass:NSString.class] || ![finding isKindOfClass:NSString.class]) return NO;
    NSArray<NSDictionary *> *entries=self.entriesByEffect[identifier];
    if (!entries.count) return NO;
    NSUInteger index=[entries indexOfObjectPassingTest:^BOOL(NSDictionary *candidate, NSUInteger i, BOOL *stop) {
        return [candidate[@"generation"] unsignedIntegerValue]==generation;
    }];
    if (index==NSNotFound) return NO;
    NSDictionary *entry=entries[index];
    if (![NMVisualFindingChoices(entry) containsObject:finding]) return NO;
    if ([entry[@"finding"] isEqual:finding]) return NO;
    // Copy both levels so an already presented review/share sheet never
    // changes underneath the user's selection.
    NSMutableDictionary *updated=[entry mutableCopy];
    updated[@"finding"]=[finding copy];
    NSMutableArray *revised=[entries mutableCopy];
    revised[index]=[updated copy];
    [self setEntries:revised forEffect:identifier];
    self.reviewRevision++;
    return YES;
}

- (BOOL)clearReviewsAtRevision:(NSUInteger)revision {
    if (self.running || revision!=self.reviewRevision || !self.entriesByEffect.count) return NO;
    self.entriesByEffect=nil;
    self.nextClassNumber=0;
    self.classNumber=0;
    self.mountedCount=0;
    self.targetCount=0;
    self.identifier=nil;
    self.targetClass=nil;
    self.endReason=nil;
    self.elapsed=0;
    self.started=0;
    self.evidence=NMPreviewWaiting;
    self.interrupted=NO;
    // The old start confirmation must also become invalid. Do not roll
    // back to generation zero when the most recent snapshot becomes empty.
    self.generation++;
    self.reviewRevision++;
    return YES;
}

- (BOOL)didMount {
    return self.evidence==NMPreviewMounted;
}

- (BOOL)allTargetsMounted {
    return self.targetCount>0 && self.mountedCount==self.targetCount;
}

- (void)observeRole:(NSString *)role
           decision:(NMVisualDecision)decision
          installed:(NMVisualEffects)installed {
    // The legacy role-only caller can identify a sole group member. Never
    // let an unnamed observation supply evidence for multiple classes.
    if (self.targetClass || self.targetRoles.count!=1) return;
    [self observeClass:self.targetRoles.allKeys.firstObject role:role decision:decision installed:installed];
}

- (void)observeClass:(NSString *)name role:(NSString *)role
            decision:(NMVisualDecision)decision installed:(NMVisualEffects)installed {
    if (self.allTargetsMounted || decision.disposition!=NMVisualTrack || ![self includesClass:name] ||
        ![role isEqual:self.targetRoles[name]] || [self.mountedClasses containsObject:name]) return;
    // Retain the strongest evidence from this test, even after navigating
    // back to settings has detached the target. Never count a previous test.
    NMPreviewEvidence observed=NMPreviewSizeBlocked;
    if (decision.effects & self.activeEffect) {
        observed=(installed & self.activeEffect) ? NMPreviewMounted : NMPreviewNotMounted;
    }
    if (observed==NMPreviewMounted) {
        [self.mountedClasses addObject:[name copy]];
        self.mountedCount=self.mountedClasses.count;
    }
    if (observed>self.evidence) self.evidence=observed;
}

- (void)recordInterruptionForEffects:(NMVisualEffects)effects {
    if (self.running && !self.targetClass && (self.activeEffect & effects)) self.interrupted=YES;
}

- (void)recordInterruptionForClass:(NSString *)name effects:(NMVisualEffects)effects {
    if ([self includesClass:name] && (self.activeEffect & effects)) self.interrupted=YES;
}

- (NSDictionary *)snapshotAtUptime:(NSTimeInterval)now {
    if (!self.identifier) return @{};
    NSTimeInterval elapsed=self.elapsed;
    if (self.running) elapsed=[self mustExpireAtUptime:now] ? NMVisualPreviewDuration : now-self.started;
    NSArray *labels=@[@"waiting",@"sizeBlocked",@"notMounted",@"mounted"];
    return @{@"identifier":self.identifier, @"generation":@(self.generation),
             @"active":@(self.running), @"durationSeconds":@(NMVisualPreviewDuration),
             @"singleClass":@(self.targetClass!=nil),
             @"targetCount":@(self.targetCount),@"mountedCount":@(self.mountedCount),
             @"elapsedSeconds":@(floor(elapsed)),
             @"remainingSeconds":@(self.running ? ceil(NMVisualPreviewDuration-elapsed) : 0),
             @"interrupted":@(self.interrupted),
             @"evidence":labels[self.evidence], @"endReason":self.endReason ?: @""};
}
@end

NSDictionary<NSString *,NSNumber *> *NMEffectiveFeatureRequests(
    NSDictionary<NSString *,NSNumber *> *saved, NSDictionary *preview) {
    if (![saved isKindOfClass:NSDictionary.class]) return @{};
    if (![preview isKindOfClass:NSDictionary.class] || ![preview[@"active"] isEqual:@YES])
        return [saved copy];
    NSString *target=preview[@"identifier"];
    NSDictionary *bits=NMVisualFeatureBits();
    if (![target isKindOfClass:NSString.class] || !bits[target] || !saved[target]) return [saved copy];
    NSMutableDictionary *requests=[saved mutableCopy];
    for (NSString *key in bits) {
        if (saved[key]) requests[key]=@([key isEqualToString:target]);
    }
    return [requests copy];
}

NSString *NMVisualPreviewResultText(NSDictionary *snapshot) {
    NSString *evidence=snapshot[@"evidence"];
    NSString *coverage=NMVisualCoverageText(snapshot);
    if ([snapshot[@"interrupted"] boolValue]) {
        NSString *warning=@"页面重新设置了样式。已暂停冲突组件的效果。";
        return coverage.length ? [NSString stringWithFormat:@"%@。%@",coverage,warning] : warning;
    }
    if (coverage.length) {
        NSString *tip=[snapshot[@"targetCount"] isEqual:snapshot[@"mountedCount"]]
            ? @"请在原页面核对显示和点击。" : @"还有组件未挂载，请分开预览核对。";
        if ([evidence isEqual:@"sizeBlocked"]) tip=@"已连接的组件尺寸未达到要求。";
        if ([evidence isEqual:@"waiting"] && [snapshot[@"active"] boolValue]) tip=@"请返回目标页面查看。";
        return [NSString stringWithFormat:@"%@。%@",coverage,tip];
    }
    if ([evidence isEqual:@"mounted"]) return @"本次曾挂载样式，显示效果需在原页面核对。";
    if ([evidence isEqual:@"notMounted"]) return @"已连接目标组件，未检测到样式挂载。";
    if ([evidence isEqual:@"sizeBlocked"]) return @"已连接目标组件，尺寸未达到要求。";
    if ([evidence isEqual:@"waiting"]) return [snapshot[@"active"] boolValue]
        ? @"等待目标组件，请返回对应页面查看。" : @"本次没有连接到已确认的目标组件。";
    return @"未采集预览结果";
}

NSString *NMVisualPreviewEndText(NSDictionary *snapshot) {
    if ([snapshot[@"active"] boolValue]) return @"预览中";
    NSString *reason=snapshot[@"endReason"];
    if ([reason isEqual:@"manual"]) return @"已手动结束";
    if ([reason isEqual:@"timeout"]) return @"已到时结束";
    if ([reason isEqual:@"background"]) return @"进入后台后结束";
    if ([reason isEqual:@"settings"]) return @"修改视觉设置后结束";
    if ([reason isEqual:@"verification"]) return @"组件确认变更后结束";
    return @"未开始";
}
