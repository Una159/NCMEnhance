#import "NMVisualPreview.h"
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

NMVisualDecision NMVisualResolveWithPreview(NSString *role, NSString *previousRole,
    BOOL attached, BOOL approved, NMVisualEffects saved, NMVisualEffects preview,
    double width, double height) {
    if (!NMPreviewIsSingleEffect(preview))
        return NMVisualResolve(role,previousRole,attached,approved,saved,width,height);
    NMVisualDecision decision=NMVisualResolve(role,previousRole,attached,approved,
                                               saved | preview,width,height);
    decision.effects &= preview;
    return decision;
}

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
@property(nonatomic,copy) NSString *endReason;
@property(nonatomic) NSTimeInterval started;
@property(nonatomic) NSTimeInterval elapsed;
@property(nonatomic) NMPreviewEvidence evidence;
@property(nonatomic) BOOL interrupted;
@end

@implementation NMVisualPreviewSession
- (BOOL)beginIdentifier:(NSString *)identifier
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now {
    if (self.running || self.generation!=generation || !isfinite(now) || now<0 ||
        ![identifier isKindOfClass:NSString.class] || !identifier.length) return NO;
    NMVisualEffects effect=(NMVisualEffects)[NMVisualFeatureBits()[identifier] unsignedIntegerValue];
    if (!NMPreviewIsSingleEffect(effect)) return NO;

    // A stale action sheet or an unrelated approval cannot grant access.
    BOOL approved=NO;
    for (NSString *role in NMVisualApprovedRoles(records).allValues) {
        if (NMVisualScope(role) & effect) { approved=YES; break; }
    }
    if (!approved) return NO;
    self.generation++;
    self.identifier=identifier;
    self.activeEffect=effect;
    self.started=now;
    self.elapsed=0;
    self.endReason=nil;
    self.evidence=NMPreviewWaiting;
    self.interrupted=NO;
    self.running=YES;
    return YES;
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
    return YES;
}

- (BOOL)didMount {
    return self.evidence==NMPreviewMounted;
}

- (void)observeRole:(NSString *)role
           decision:(NMVisualDecision)decision
          installed:(NMVisualEffects)installed {
    if (!self.running || self.didMount || decision.disposition!=NMVisualTrack ||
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
    if (self.running && (self.activeEffect & effects)) self.interrupted=YES;
}

- (NSDictionary *)snapshotAtUptime:(NSTimeInterval)now {
    if (!self.identifier) return @{};
    NSTimeInterval elapsed=self.elapsed;
    if (self.running) elapsed=[self mustExpireAtUptime:now] ? NMVisualPreviewDuration : now-self.started;
    NSArray *labels=@[@"waiting",@"sizeBlocked",@"notMounted",@"mounted"];
    return @{@"identifier":self.identifier, @"generation":@(self.generation),
             @"active":@(self.running), @"durationSeconds":@(NMVisualPreviewDuration),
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
