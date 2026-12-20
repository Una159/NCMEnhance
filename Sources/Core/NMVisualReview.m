#import "NMVisualReview.h"
#import "NMFeatureStatus.h"
#import "NMVisualPreview.h"

NSString *const NMVisualFindingPending=@"pending";
NSString *const NMVisualFindingNormal=@"normal";

NSArray<NSString *> *NMVisualReviewIdentifiers(void) {
    static NSArray *ordered;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        ordered=[NMVisualFeatureBits() keysSortedByValueUsingSelector:@selector(compare:)];
    });
    return ordered;
}

static NSDictionary<NSString *,NSString *> *NMFindingTitles(void) {
    static NSDictionary *titles;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        titles=@{NMVisualFindingPending:@"待核对",NMVisualFindingNormal:@"显示与操作正常",
                 @"invisible":@"未见效果",@"blank":@"白屏",@"layout":@"错位或遮挡",
                 @"touch":@"点击失效",@"lag":@"卡顿或延迟"};
    });
    return titles;
}

NSString *NMVisualFindingTitle(NSString *finding) {
    NSString *title=[finding isKindOfClass:NSString.class] ? NMFindingTitles()[finding] : nil;
    return title ?: NMFindingTitles()[NMVisualFindingPending];
}

// Even a visually successful mount does not confer a pass. A person must
// confirm both appearance and interaction after an uninterrupted test.
NSArray<NSString *> *NMVisualFindingChoices(NSDictionary *record) {
    if (![record isKindOfClass:NSDictionary.class] || ![record[@"active"] isEqual:@NO] ||
        ![record[@"identifier"] isKindOfClass:NSString.class] ||
        !NMVisualFeatureBits()[record[@"identifier"]]) return @[];
    NSString *end=record[@"endReason"];
    if (![@[@"manual",@"timeout",@"background",@"settings",@"verification"] containsObject:end]) return @[];
    NSMutableArray *options=[NSMutableArray array];
    if (([end isEqual:@"manual"] || [end isEqual:@"timeout"]) &&
        [record[@"evidence"] isEqual:@"mounted"] && [record[@"interrupted"] isEqual:@NO]) {
        [options addObject:NMVisualFindingNormal];
    }
    // A blank page or a missing effect is useful feedback even if nothing
    // mounted. Never infer causality or turn an issue into an approval.
    [options addObjectsFromArray:@[@"invisible",@"blank",@"layout",@"touch",@"lag"]];
    [options addObject:NMVisualFindingPending];
    return [options copy];
}

NSString *NMVisualEvidenceSummary(NSDictionary *record) {
    NSString *evidence=record[@"evidence"];
    if ([record[@"interrupted"] isEqual:@YES])
        return [evidence isEqual:@"mounted"] ? @"曾挂载，存在样式冲突" : @"样式冲突";
    if ([evidence isEqual:@"mounted"]) return @"曾挂载";
    if ([evidence isEqual:@"notMounted"]) return @"已连接，未挂载";
    if ([evidence isEqual:@"sizeBlocked"]) return @"尺寸不符";
    if ([evidence isEqual:@"waiting"]) return @"未连接目标组件";
    return @"未采集";
}

NSString *NMVisualElapsedText(NSDictionary *record) {
    NSNumber *elapsed=record[@"elapsedSeconds"];
    if (![elapsed isKindOfClass:NSNumber.class] || !(elapsed.doubleValue>=0) ||
        elapsed.doubleValue>NMVisualPreviewDuration) return @"时长未知";
    if (!elapsed.unsignedIntegerValue) return @"不足 1 秒";
    return [NSString stringWithFormat:@"%lu 秒",(unsigned long)elapsed.unsignedIntegerValue];
}

static NSDictionary *NMReviewRecord(NSDictionary *review, NSString *identifier) {
    NSDictionary *entries=review[@"records"];
    if (![entries isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *record=entries[identifier];
    if (![record isKindOfClass:NSDictionary.class] || ![record[@"identifier"] isEqual:identifier] ||
        !NMVisualFindingChoices(record).count) return nil;
    return record;
}

static NSString *NMCheckedFinding(NSDictionary *record) {
    NSString *finding=record[@"finding"];
    return [finding isKindOfClass:NSString.class] && [NMVisualFindingChoices(record) containsObject:finding]
        ? finding : NMVisualFindingPending;
}

NSString *NMVisualReviewSummary(NSDictionary *review) {
    NSUInteger completed=0, reviewed=0, issues=0;
    NSArray *identifiers=NMVisualReviewIdentifiers();
    for (NSString *identifier in identifiers) {
        NSDictionary *record=NMReviewRecord(review,identifier);
        if (!record) continue;
        completed++;
        NSString *finding=NMCheckedFinding(record);
        if ([finding isEqual:NMVisualFindingPending]) continue;
        reviewed++;
        if (![finding isEqual:NMVisualFindingNormal]) issues++;
    }
    return [NSString stringWithFormat:@"已预览 %lu/%lu · 已核对 %lu · 异常 %lu",
            (unsigned long)completed,(unsigned long)identifiers.count,
            (unsigned long)reviewed,(unsigned long)issues];
}

static NSString *NMVersion(NSString *value) {
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length]>32) return @"-";
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789."] invertedSet];
    return [value rangeOfCharacterFromSet:invalid].location==NSNotFound ? value : @"-";
}

static NSString *NMShortCommit(NSString *commit) {
    if (![commit isKindOfClass:NSString.class] || commit.length!=40) return @"-";
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    return [commit rangeOfCharacterFromSet:invalid].location==NSNotFound ? [commit substringToIndex:12] : @"-";
}

NSString *NMVisualReviewReport(NSDictionary *review, NSDictionary<NSString *,NSString *> *titles,
                               NSDictionary *environment) {
    if (![review[@"running"] isEqual:@NO]) return nil;
    NSMutableArray *rows=[NSMutableArray array];
    // Never enumerate arbitrary dictionary keys, user-authored text or
    // timestamps. A report contains only the latest completed test per ID.
    for (NSString *identifier in NMVisualReviewIdentifiers()) {
        NSDictionary *record=NMReviewRecord(review,identifier);
        if (!record) continue;
        NSString *title=titles[identifier] ?: identifier;
        // Scope is useful context for a symptom, but a runtime class name is
        // strictly local. Never append targetClass or verification metadata.
        NSString *scope=[record[@"singleClass"] isEqual:@YES] ? @"单类预览" : @"整组预览";
        [rows addObject:[NSString stringWithFormat:@"%@：%@\n  %@ · %@ · %@ · %@",
            title,NMVisualFindingTitle(NMCheckedFinding(record)),scope,NMVisualElapsedText(record),
            NMVisualPreviewEndText(record),NMVisualEvidenceSummary(record)]];
    }
    if (!rows.count) return nil;
    NSString *runtime=[environment[@"simulator"] isEqual:@YES] ? @"模拟器" : @"设备";
    return [NSString stringWithFormat:
        @"NCMEnhance 视觉预览记录 · %@\n构建 %@ · %@\n客户端 %@ (%@) · iOS %@\n%@\n\n%@\n\n"
         @"每项仅列本次运行的最近一次预览。显示与操作由用户核对，挂载不代表可见。",
        runtime,NMVersion(environment[@"pluginBuild"]),NMShortCommit(environment[@"commit"]),
        NMVersion(environment[@"appVersion"]),NMVersion(environment[@"appBuild"]),
        NMVersion(environment[@"systemVersion"]),NMVisualReviewSummary(review),
        [rows componentsJoinedByString:@"\n"]];
}
