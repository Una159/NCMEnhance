#import "NMFeatureStatus.h"
#import "NMVisualSession.h"
#import "NMStrongGlassPolicy.h"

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

NSString *NMVisualRoleTitle(NSString *role) {
    static NSDictionary *titles;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        titles=@{@"tab":@"底栏",@"playbar":@"迷你播放条",@"search":@"搜索",
                 @"navigation":@"导航",@"player":@"播放页",@"playback":@"播放组件"};
    });
    return role ? (titles[role] ?: role) : @"";
}

static NSDictionary *NMMetricsForEffect(NSDictionary<NSString *,NSString *> *roles,
                                         NSArray<NSDictionary *> *samples, NMVisualEffects effect, BOOL allowLive) {
    NSUInteger approved=0, attached=0, blocked=0, mounted=0, paused=0, automatic=0;
    for (NSString *role in roles.objectEnumerator) {
        if (NMVisualScope(role) & effect) approved++;
    }
    for (NSDictionary *sample in samples) {
        NSString *name=sample[@"class"];
        NSString *role=name ? roles[name] : nil;
        BOOL live=!role && allowLive && [NMHostContainerRole(name) isEqual:sample[@"automaticRole"]];
        if (live) role=sample[@"automaticRole"];
        if (!(NMVisualScope(role) & effect)) continue;
        if (live) automatic++;
        attached++;
        NMVisualEffects fit=NMVisualPlan(role,effect,YES,[sample[@"width"] doubleValue],
                                         [sample[@"height"] doubleValue]);
        if (!fit) blocked++;
        // A planned or previously applied effect is not live evidence.
        if ([sample[@"paused"] unsignedIntegerValue] & effect) paused++;
        else if ([sample[@"installed"] unsignedIntegerValue] & effect) mounted++;
    }
    NSMutableDictionary *metrics=[@{@"approvedClasses":@(approved),@"attached":@(attached),
             @"sizeBlocked":@(blocked),@"mounted":@(mounted),@"paused":@(paused)} mutableCopy];
    if (automatic) metrics[@"automatic"]=@(automatic);
    return [metrics copy];
}

NSDictionary<NSString *,NSDictionary *> *NMVisualLiveMetricsForPreview(
    NSDictionary<NSString *,NSString *> *approvedRoles, NSArray<NSDictionary *> *observations,
    NSString *identifier, NSString *targetClass) {
    NSDictionary<NSString *,NSNumber *> *bits=NMVisualFeatureBits();
    NSMutableDictionary *result=[NSMutableDictionary dictionaryWithCapacity:bits.count];
    for (NSString *key in bits) {
        NSDictionary *roles=approvedRoles;
        if (targetClass && [key isEqual:identifier]) {
            NSString *role=approvedRoles[targetClass];
            roles=role ? @{targetClass:role} : @{};
        }
        result[key]=NMMetricsForEffect(roles,observations,(NMVisualEffects)bits[key].unsignedIntegerValue,
                                       ![key isEqual:identifier]);
    }
    return [result copy];
}

NSDictionary<NSString *,NSDictionary *> *NMVisualLiveMetrics(
    NSDictionary<NSString *,NSString *> *approvedRoles, NSArray<NSDictionary *> *observations) {
    return NMVisualLiveMetricsForPreview(approvedRoles,observations,nil,nil);
}

NSArray<NSDictionary *> *NMVisualTargetRows(NSDictionary<NSString *,NSString *> *approvedRoles,
                                           NSArray<NSDictionary *> *observations, NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class]) return @[];
    NMVisualEffects effect=(NMVisualEffects)NMVisualFeatureBits()[identifier].unsignedIntegerValue;
    if (!effect) return @[];

    // Bucket the small weak-index snapshot once, never rescan a window or
    // multiply work by the number of previously approved classes.
    NSMutableDictionary *byClass=[NSMutableDictionary dictionary];
    for (NSString *name in approvedRoles) {
        NSString *role=NMVisualRoleForClassName(name);
        if ([role isEqual:approvedRoles[name]] && (NMVisualScope(role) & effect))
            byClass[name]=[NSMutableArray array];
    }
    for (NSDictionary *sample in observations) {
        if (![sample isKindOfClass:NSDictionary.class]) continue;
        NSString *name=sample[@"class"];
        if ([name isKindOfClass:NSString.class]) [byClass[name] addObject:sample];
    }
    NSMutableArray *rows=[NSMutableArray arrayWithCapacity:byClass.count];
    for (NSString *name in [byClass.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *role=approvedRoles[name];
        NSDictionary *metrics=NMMetricsForEffect(@{name:role},byClass[name],effect,NO);
        [rows addObject:@{@"class":name,@"role":role,@"metrics":metrics}];
    }
    return [rows copy];
}

static NSString *NMWaitingForHost(NSString *identifier, NSDictionary *snapshot) {
    NSDictionary *checks=snapshot[@"hostContainers"][@"byRole"];
    if (!checks) return @"需先确认组件";
    NMVisualEffects effect=NMVisualFeatureBits()[identifier].unsignedIntegerValue;
    NSString *role=nil;
    if (effect & (NMVisualTabGlass|NMVisualTabShadow)) role=@"tab";
    if (effect & (NMVisualPlaybarGlass|NMVisualPlaybarShadow)) role=@"playbar";
    if (effect==NMVisualSoftening) role=@"player";
    if (!role) return @"等待底栏、播放条或播放页";
    NSString *status=checks[role];
    if ([status isEqual:@"blocked"]) return @"已被组件验证记录拦截";
    if ([status isEqual:@"ambiguous"]) return @"发现多个组件，暂不应用";
    if ([status isEqual:@"position"]) return @"组件不在底部，暂不应用";
    if ([status isEqual:@"size"]) return @"组件尺寸不匹配";
    if ([status isEqual:@"owner"]) return @"页面归属不匹配";
    if ([status isEqual:@"hidden"] || [status isEqual:@"clipped"]) return @"组件当前不可见";
    if ([status isEqual:@"ready"]) return @"已识别，等待挂载";
    if ([snapshot[@"applicationsByFeature"][identifier] unsignedIntegerValue]) return @"本次曾挂载，当前未连接";
    if ([role isEqual:@"player"]) return @"等待打开完整播放页";
    if ([role isEqual:@"playbar"]) return @"未识别播放条，播放歌曲后返回首页";
    return @"等待首页底栏";
}

NSString *NMFeatureStatusWithVisualSnapshot(NSString *identifier, BOOL enabled,
                                            NSInteger availability, NSDictionary *snapshot) {
    NSString *fallback=NMFeatureStatusText(identifier,enabled,availability);
    if (availability==2 && enabled && ![snapshot[@"preview"][@"active"] boolValue]) {
        NSDictionary *strong=snapshot[@"strongGlass"];
        NSString *role=NMStrongGlassFeatureRole(identifier);
        if ([identifier isEqual:NMTabGlassID] && [strong[@"requested"][@"tab"] boolValue]) role=@"tab";
        if ([strong[@"strategy"] boolValue] && [identifier isEqual:NMPlaybarGlassID]) role=@"playbar";
        if ([identifier isEqual:@"interface.player_softening"] && [strong[@"requested"][@"player"] boolValue])
            role=@"player";
        if (role && strong) {
            if ([role isEqual:@"strategy"]) return @"已开启 · 其他已启用播放组件使用强兼策略";
            NSUInteger active=[strong[@"active"][role] unsignedIntegerValue];
            if (active) return [NSString stringWithFormat:@"已开启 · 强兼挂载 %lu 处",(unsigned long)active];
            if ([strong[@"applied"][role] unsignedIntegerValue]) return @"已开启 · 本次曾挂载，等待页面";
            return [role isEqual:@"tab"] ? @"已开启 · 等待首页导航组件" : @"已开启 · 等待适配组件";
        }
    }
    if (availability!=2 || !identifier.length || !NMVisualFeatureBits()[identifier]) return fallback;
    NSDictionary *metrics=snapshot[@"liveByFeature"][identifier];
    if (![metrics isKindOfClass:NSDictionary.class]) return fallback;
    NSDictionary *preview=snapshot[@"preview"];
    BOOL previewing=[preview[@"active"] boolValue];
    BOOL selected=previewing && [preview[@"identifier"] isEqual:identifier];
    if (previewing && !selected) return enabled ? @"开关已开 · 预览期间暂停" : fallback;
    NSUInteger mounted=[metrics[@"mounted"] unsignedIntegerValue];
    if (!enabled && !selected) return mounted ? @"已关闭 · 等待还原" : fallback;
    NSString *prefix=selected ? ([preview[@"singleClass"] boolValue] ? @"单类预览" : @"临时预览") : @"已开启";
    NSString *detail=nil;
    NSUInteger attached=[metrics[@"attached"] unsignedIntegerValue];
    NSUInteger paused=[metrics[@"paused"] unsignedIntegerValue];
    if ([snapshot[@"refreshPending"] boolValue]) detail=@"正在更新";
    else if (![metrics[@"approvedClasses"] unsignedIntegerValue] && ![metrics[@"automatic"] unsignedIntegerValue])
        detail=selected ? @"需先确认组件" : NMWaitingForHost(identifier,snapshot);
    else if (!attached) detail=@"等待已确认组件进入页面";
    else if (paused && mounted) {
        detail=[NSString stringWithFormat:@"已挂载 %lu/%lu，%lu 个组件因冲突暂停",
                (unsigned long)mounted,(unsigned long)attached,(unsigned long)paused];
    } else if (paused) {
        detail=selected ? @"页面重设了样式，已暂停冲突组件" : @"页面重设了样式，关闭后重开可重试";
    } else if (mounted) {
        NSString *match=[metrics[@"automatic"] unsignedIntegerValue] ? @"自动识别 · " : @"";
        detail=[NSString stringWithFormat:@"%@已挂载 %lu/%lu",match,(unsigned long)mounted,(unsigned long)attached];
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
    NSMutableArray *collecting=[NSMutableArray array], *rejected=[NSMutableArray array];
    NSMutableSet<NSString *> *handled=[NSMutableSet set];
    for (NSString *name in [approved.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (!NMReviewIncludesRole(approved[name],identifier)) continue;
        [saved addObject:@{@"class":name,@"role":approved[name],@"observations":seen[name] ?: @0,
                           @"approved":@YES,@"rejected":@NO}];
        [handled addObject:name];
    }
    // Persisted rejections remain discoverable after restart or observation
    // reset. A restored denial remains blocked until the user confirms it.
    NSMutableDictionary<NSString *,NSDictionary *> *denied=[NSMutableDictionary dictionary];
    for (id key in records) {
        id entry=records[key];
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *name=entry[@"class"], *role=NMVisualRoleForClassName(name);
        if (!NMReviewIncludesRole(role,identifier) || ![key isEqual:NMVisualRecordKey(name,role)] ||
            !NMVisualDenialMatches(entry,name,role)) continue;
        denied[name]=entry;
    }
    for (NSString *name in [denied.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSDictionary *entry=denied[name];
        NSNumber *count=seen[name] ?: @0;
        BOOL reconsidering=NMVisualReviewIsPending(entry,name,entry[@"role"]);
        NSMutableArray *destination=reconsidering ? (count.unsignedIntegerValue>=2 ? pending : collecting) : rejected;
        [destination addObject:@{@"class":name,@"role":entry[@"role"],@"observations":count,
                                 @"approved":@NO,@"rejected":@(!reconsidering),@"reviewPending":@(reconsidering)}];
        [handled addObject:name];
    }
    for (NSString *name in [seen.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if ([handled containsObject:name]) continue;
        NSString *role=NMVisualRoleForClassName(name);
        NSMutableArray *destination=seen[name].unsignedIntegerValue>=2 ? pending : collecting;
        [destination addObject:@{@"class":name,@"role":role,@"observations":seen[name],
                                 @"approved":@NO,@"rejected":@NO}];
    }
    return @{@"approved":[saved copy],@"pending":[pending copy],@"collecting":[collecting copy],
             @"rejected":[rejected copy]};
}

NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroups(
    NSArray<NSDictionary *> *candidates, NSDictionary *records) {
    return NMVisualReviewGroupsForFeature(candidates,records,nil);
}
