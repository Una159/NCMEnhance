#import "NMFeatureStatus.h"
#import "NMVisualSession.h"

static NSDictionary<NSString *,NSNumber *> *NMVisualFeatureBits(void) {
    static NSDictionary *bits;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        bits=@{NMTabGlassID:@(NMVisualTabGlass), NMPlaybarGlassID:@(NMVisualPlaybarGlass),
               NMTabShadowID:@(NMVisualTabShadow), NMPlaybarShadowID:@(NMVisualPlaybarShadow),
               @"interface.verified_visual_adapter":@(NMVisualCorners),
               @"interface.player_softening":@(NMVisualSoftening)};
    });
    return bits;
}

BOOL NMFeatureRequiresComponentApproval(NSString *identifier) {
    if (!identifier.length) return NO;
    return NMVisualFeatureBits()[identifier]!=nil ||
           [identifier isEqualToString:@"interface.glass_surface"] ||
           [identifier isEqualToString:@"interface.floating_shadow"];
}

NSString *NMFeatureStatusText(NSString *identifier, BOOL enabled, NSInteger availability) {
    if (!enabled) return availability==0 ? @"已关闭 · 当前版本不可用" : @"已关闭";
    if (availability==0) return @"已开启 · 当前版本不可用";
    if (availability==1) return @"已开启 · 版本待验证";
    if (NMFeatureRequiresComponentApproval(identifier)) return @"已开启 · 需已确认组件";
    return @"已开启 · 实际效果待验证";
}

NSDictionary<NSString *,NSDictionary *> *NMVisualLiveMetrics(
    NSDictionary<NSString *,NSString *> *approvedRoles, NSArray<NSDictionary *> *observations) {
    NSDictionary<NSString *,NSNumber *> *bits=NMVisualFeatureBits();
    NSMutableDictionary *result=[NSMutableDictionary dictionaryWithCapacity:bits.count];
    for (NSString *identifier in bits) {
        NMVisualEffects effect=(NMVisualEffects)bits[identifier].unsignedIntegerValue;
        NSUInteger approved=0, attached=0, blocked=0, mounted=0;
        for (NSString *name in approvedRoles) {
            if (NMVisualScope(approvedRoles[name]) & effect) approved++;
        }
        for (NSDictionary *sample in observations) {
            NSString *name=sample[@"class"];
            NSString *role=name ? approvedRoles[name] : nil;
            if (!(NMVisualScope(role) & effect)) continue;
            attached++;
            NMVisualEffects fit=NMVisualPlan(role,effect,YES,[sample[@"width"] doubleValue],
                                             [sample[@"height"] doubleValue]);
            if (!fit) blocked++;
            // Count only properties/materials still present on the view.
            // A recorded application, or a pending plan, is not live evidence.
            if ([sample[@"installed"] unsignedIntegerValue] & effect) mounted++;
        }
        result[identifier]=@{@"approvedClasses":@(approved),@"attached":@(attached),
                             @"sizeBlocked":@(blocked),@"mounted":@(mounted)};
    }
    return [result copy];
}

NSString *NMFeatureStatusWithVisualSnapshot(NSString *identifier, BOOL enabled,
                                            NSInteger availability, NSDictionary *snapshot) {
    NSString *fallback=NMFeatureStatusText(identifier,enabled,availability);
    if (availability!=2 || !identifier.length || !NMVisualFeatureBits()[identifier]) return fallback;
    NSDictionary *metrics=snapshot[@"liveByFeature"][identifier];
    if (![metrics isKindOfClass:NSDictionary.class]) return fallback;
    NSUInteger mounted=[metrics[@"mounted"] unsignedIntegerValue];
    if (!enabled) return mounted ? @"已关闭 · 等待还原" : fallback;
    if ([snapshot[@"refreshPending"] boolValue]) return @"已开启 · 正在更新";
    if (![metrics[@"approvedClasses"] unsignedIntegerValue]) return @"已开启 · 需先确认组件";
    NSUInteger attached=[metrics[@"attached"] unsignedIntegerValue];
    if (!attached) return @"已开启 · 等待已确认组件进入页面";
    if (mounted) {
        return [NSString stringWithFormat:@"已开启 · 已挂载 %lu/%lu",
                (unsigned long)mounted,(unsigned long)attached];
    }
    if ([metrics[@"sizeBlocked"] unsignedIntegerValue]>=attached)
        return @"已开启 · 组件尺寸未达要求";
    return @"已开启 · 组件已连接，样式未挂载";
}

NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroups(
    NSArray<NSDictionary *> *candidates, NSDictionary *records) {
    NSDictionary *approved=NMVisualApprovedRoles(records);
    NSMutableDictionary *seen=[NSMutableDictionary dictionary];
    for (NSDictionary *item in candidates) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *name=item[@"class"];
        NSString *role=NMVisualRoleForClassName(name);
        if (!role || ![role isEqual:item[@"role"]] ||
            ![item[@"stableCandidate"] isEqual:@YES] || ![item[@"uiView"] isEqual:@YES]) continue;
        NSNumber *count=item[@"observations"];
        if (![count isKindOfClass:NSNumber.class] || count.integerValue<2) continue;
        seen[name]=count;
    }
    NSMutableArray *saved=[NSMutableArray array], *pending=[NSMutableArray array];
    for (NSString *name in [approved.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [saved addObject:@{@"class":name,@"role":approved[name],@"observations":seen[name] ?: @0,
                           @"approved":@YES,@"rejected":@NO}];
    }
    for (NSString *name in [seen.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (approved[name]) continue;
        NSString *role=NMVisualRoleForClassName(name);
        NSDictionary *entry=records[NMVisualRecordKey(name,role)];
        BOOL rejected=[entry isKindOfClass:NSDictionary.class] && [entry[@"class"] isEqual:name] &&
                      [entry[@"role"] isEqual:role] && [entry[@"approved"] isEqual:@NO];
        [pending addObject:@{@"class":name,@"role":role,@"observations":seen[name],
                             @"approved":@NO,@"rejected":@(rejected)}];
    }
    return @{@"approved":[saved copy],@"pending":[pending copy]};
}
