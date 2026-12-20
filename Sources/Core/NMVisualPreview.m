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

@implementation NMVisualPreviewSelection {
    NSDictionary *_approvals;
    NSNumber *_revision;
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
    _retest=review[@"records"][identifier]!=nil;
    _approvals=NMEligibleRecords(identifier,records);
    _targets=NMVisualTargetRows(NMVisualApprovedRoles(_approvals),observations,identifier);
    return _targets.count ? self : nil;
}

- (BOOL)offersClass:(NSString *)targetClass {
    if (!targetClass) return self.targets.count>1;
    NSString *role=NMVisualRoleForClassName(targetClass);
    return role && _approvals[NMVisualRecordKey(targetClass,role)]!=nil;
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
@property(nonatomic,copy) NSDictionary<NSString *,NSDictionary *> *records;
@end

@implementation NMVisualPreviewSession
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
    BOOL approved=NO;
    for (NSString *name in roles) {
        if (targetClass && ![targetClass isEqual:name]) continue;
        if (NMVisualScope(roles[name]) & effect) { approved=YES; break; }
    }
    if (!approved) return NO;
    // Only a successfully admitted retest supersedes a previous finding.
    // A refused start must not erase the user's completed work.
    if (self.records[identifier]) {
        NSMutableDictionary *remaining=[self.records mutableCopy];
        [remaining removeObjectForKey:identifier];
        self.records=remaining;
    }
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
    return self.running && (!self.targetClass || [self.targetClass isEqual:name]);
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
    if (self.targetClass) entry[@"targetClass"]=self.targetClass;
    NSMutableDictionary *records=[NSMutableDictionary dictionaryWithDictionary:self.records ?: @{}];
    records[self.identifier]=[entry copy];
    self.records=records;
    self.reviewRevision++;
    return YES;
}

- (NSDictionary *)reviewSnapshot {
    NSMutableDictionary *review=[@{@"revision":@(self.reviewRevision),@"generation":@(self.generation),
                                    @"running":@(self.running),@"records":self.records ?: @{}} mutableCopy];
    if (self.running && self.targetClass) review[@"targetClass"]=self.targetClass;
    return [review copy];
}

- (BOOL)recordFinding:(NSString *)finding
        forIdentifier:(NSString *)identifier
           generation:(NSUInteger)generation
             revision:(NSUInteger)revision {
    if (self.running || self.reviewRevision!=revision || !generation ||
        ![identifier isKindOfClass:NSString.class] || ![finding isKindOfClass:NSString.class]) return NO;
    NSDictionary *entry=self.records[identifier];
    if (!entry || [entry[@"generation"] unsignedIntegerValue]!=generation ||
        ![NMVisualFindingChoices(entry) containsObject:finding]) return NO;
    if ([entry[@"finding"] isEqual:finding]) return NO;
    // Copy both levels so an already presented review/share sheet never
    // changes underneath the user's selection.
    NSMutableDictionary *updated=[entry mutableCopy];
    updated[@"finding"]=[finding copy];
    NSMutableDictionary *records=[self.records mutableCopy];
    records[identifier]=[updated copy];
    self.records=records;
    self.reviewRevision++;
    return YES;
}

- (BOOL)clearReviewsAtRevision:(NSUInteger)revision {
    if (self.running || revision!=self.reviewRevision || !self.records.count) return NO;
    self.records=nil;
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

- (void)observeRole:(NSString *)role
           decision:(NMVisualDecision)decision
          installed:(NMVisualEffects)installed {
    [self observeClass:nil role:role decision:decision installed:installed];
}

- (void)observeClass:(NSString *)name role:(NSString *)role
            decision:(NMVisualDecision)decision installed:(NMVisualEffects)installed {
    if (![self includesClass:name] || self.didMount || decision.disposition!=NMVisualTrack ||
        (self.targetClass && ![role isEqual:NMVisualRoleForClassName(name)]) ||
        !(NMVisualScope(role) & self.activeEffect)) return;
    // Retain the strongest evidence from this test, even after navigating
    // back to settings has detached the target. Never count a previous test.
    NMPreviewEvidence observed=NMPreviewSizeBlocked;
    if (decision.effects & self.activeEffect) {
        observed=(installed & self.activeEffect) ? NMPreviewMounted : NMPreviewNotMounted;
    }
    if (observed>self.evidence) self.evidence=observed;
}

- (void)recordInterruptionForEffects:(NMVisualEffects)effects {
    [self recordInterruptionForClass:nil effects:effects];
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
    if ([snapshot[@"interrupted"] boolValue])
        return @"页面重新设置了样式。已暂停冲突组件的效果，避免重复覆盖。";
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
