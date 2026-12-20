#import "NMFeatureStatus.h"
#import "NMVisualSession.h"

NSDictionary<NSString *,NSNumber *> *NMVisualFeatureBits(void) {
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
        NSUInteger approved=0, attached=0, blocked=0, mounted=0, paused=0;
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
            if ([sample[@"paused"] unsignedIntegerValue] & effect) paused++;
            else if ([sample[@"installed"] unsignedIntegerValue] & effect) mounted++;
        }
        result[identifier]=@{@"approvedClasses":@(approved),@"attached":@(attached),
                             @"sizeBlocked":@(blocked),@"mounted":@(mounted),@"paused":@(paused)};
    }
    return [result copy];
}

NSString *NMFeatureStatusWithVisualSnapshot(NSString *identifier, BOOL enabled,
                                            NSInteger availability, NSDictionary *snapshot) {
    NSString *fallback=NMFeatureStatusText(identifier,enabled,availability);
    if (availability!=2 || !identifier.length || !NMVisualFeatureBits()[identifier]) return fallback;
    NSDictionary *metrics=snapshot[@"liveByFeature"][identifier];
    if (![metrics isKindOfClass:NSDictionary.class]) return fallback;
    NSDictionary *preview=snapshot[@"preview"];
    BOOL previewing=[preview[@"active"] boolValue];
    BOOL selected=previewing && [preview[@"identifier"] isEqual:identifier];
    if (previewing && !selected) return enabled ? @"开关已开 · 预览期间暂停" : fallback;
    NSUInteger mounted=[metrics[@"mounted"] unsignedIntegerValue];
    if (!enabled && !selected) return mounted ? @"已关闭 · 等待还原" : fallback;
    NSString *prefix=selected ? @"临时预览" : @"已开启";
    NSString *detail=nil;
    NSUInteger attached=[metrics[@"attached"] unsignedIntegerValue];
    NSUInteger paused=[metrics[@"paused"] unsignedIntegerValue];
    if ([snapshot[@"refreshPending"] boolValue]) detail=@"正在更新";
    else if (![metrics[@"approvedClasses"] unsignedIntegerValue]) detail=@"需先确认组件";
    else if (!attached) detail=@"等待已确认组件进入页面";
    else if (paused && mounted) {
        detail=[NSString stringWithFormat:@"已挂载 %lu/%lu，%lu 个组件因冲突暂停",
                (unsigned long)mounted,(unsigned long)attached,(unsigned long)paused];
    } else if (paused) {
        detail=selected ? @"页面重设了样式，已暂停冲突组件" : @"页面重设了样式，关闭后重开可重试";
    } else if (mounted) {
        detail=[NSString stringWithFormat:@"已挂载 %lu/%lu",(unsigned long)mounted,(unsigned long)attached];
    } else if ([metrics[@"sizeBlocked"] unsignedIntegerValue]>=attached) {
        detail=@"组件尺寸未达要求";
    } else detail=@"组件已连接，样式未挂载";
    return [NSString stringWithFormat:@"%@ · %@",prefix,detail];
}

static BOOL NMReviewIncludesRole(NSString *role, NSString *identifier) {
    if (!role) return NO;
    if (!identifier) return YES;
    return (NMVisualScope(role) & NMVisualFeatureBits()[identifier].unsignedIntegerValue)!=0;
}

NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroupsForFeature(
    NSArray<NSDictionary *> *candidates, NSDictionary *records, NSString *identifier) {
    if (![records isKindOfClass:NSDictionary.class]) records=@{};
    NSDictionary *approved=NMVisualApprovedRoles(records);
    NSMutableDictionary<NSString *,NSNumber *> *seen=[NSMutableDictionary dictionary];
    for (NSDictionary *item in candidates) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *name=item[@"class"];
        NSString *role=NMVisualRoleForClassName(name);
        if (!NMReviewIncludesRole(role,identifier) || ![role isEqual:item[@"role"]] ||
            ![item[@"uiView"] isEqual:@YES]) continue;
        NSNumber *count=item[@"observations"];
        if (![count isKindOfClass:NSNumber.class] || count.integerValue<1 ||
            ![count isEqualToNumber:@(count.integerValue)]) continue;
        BOOL stable=count.integerValue>=2;
        if (![item[@"stableCandidate"] isEqual:@(stable)]) continue;
        // Repeated entries are snapshots, not additional instances.
        if (count.unsignedIntegerValue>seen[name].unsignedIntegerValue) seen[name]=count;
    }

    NSMutableArray *saved=[NSMutableArray array], *pending=[NSMutableArray array];
    NSMutableArray *collecting=[NSMutableArray array];
    for (NSString *name in [approved.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (!NMReviewIncludesRole(approved[name],identifier)) continue;
        [saved addObject:@{@"class":name,@"role":approved[name],@"observations":seen[name] ?: @0,
                           @"approved":@YES,@"rejected":@NO}];
    }
    for (NSString *name in [seen.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (approved[name]) continue;
        NSString *role=NMVisualRoleForClassName(name);
        NSDictionary *entry=records[NMVisualRecordKey(name,role)];
        BOOL rejected=[entry isKindOfClass:NSDictionary.class] && [entry[@"class"] isEqual:name] &&
                      [entry[@"role"] isEqual:role] && [entry[@"approved"] isEqual:@NO];
        NSMutableArray *destination=seen[name].unsignedIntegerValue>=2 ? pending : collecting;
        [destination addObject:@{@"class":name,@"role":role,@"observations":seen[name],
                                 @"approved":@NO,@"rejected":@(rejected)}];
    }
    return @{@"approved":[saved copy],@"pending":[pending copy],@"collecting":[collecting copy]};
}

NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroups(
    NSArray<NSDictionary *> *candidates, NSDictionary *records) {
    return NMVisualReviewGroupsForFeature(candidates,records,nil);
}
