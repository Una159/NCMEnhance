#import "NMVisualReview.h"
#import "NMFeatureStatus.h"
#import "NMVisualPreview.h"

NSString *const NMVisualFindingPending=@"pending";
NSString *const NMVisualFindingNormal=@"normal";
// Retain an entire observation round per effect plus a separate group slot.
const NSUInteger NMVisualReviewClassLimit=120;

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

static BOOL NMUnsignedCount(NSNumber *value) {
    return [value isKindOfClass:NSNumber.class] && value.doubleValue>=0 &&
           isfinite(value.doubleValue) && [value isEqualToNumber:@(value.unsignedIntegerValue)];
}

static BOOL NMValidCoverage(NSDictionary *record) {
    NSNumber *total=record[@"targetCount"], *mounted=record[@"mountedCount"];
    return NMUnsignedCount(total) && NMUnsignedCount(mounted) && total.unsignedIntegerValue>0 &&
           mounted.unsignedIntegerValue<=total.unsignedIntegerValue &&
           (![record[@"singleClass"] isEqual:@YES] || total.unsignedIntegerValue==1);
}

NSString *NMVisualReviewScopeText(NSDictionary *record) {
    if (![record[@"singleClass"] isEqual:@YES]) return @"整组预览";
    NSNumber *number=record[@"classNumber"];
    if (!NMUnsignedCount(number) || !number.unsignedIntegerValue) return @"单类预览";
    return [NSString stringWithFormat:@"单类预览 #%lu",(unsigned long)number.unsignedIntegerValue];
}

NSString *NMVisualCoverageText(NSDictionary *record) {
    if (!NMValidCoverage(record) || [record[@"targetCount"] unsignedIntegerValue]<2) return nil;
    return [NSString stringWithFormat:@"%lu/%lu 类曾挂载",
        (unsigned long)[record[@"mountedCount"] unsignedIntegerValue],
        (unsigned long)[record[@"targetCount"] unsignedIntegerValue]];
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
    if (([end isEqual:@"manual"] || [end isEqual:@"timeout"]) && NMValidCoverage(record) &&
        [record[@"mountedCount"] isEqual:record[@"targetCount"]] &&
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
    NSString *coverage=NMVisualCoverageText(record);
    if (coverage.length) {
        if ([record[@"interrupted"] isEqual:@YES]) return [coverage stringByAppendingString:@"，存在样式冲突"];
        if ([evidence isEqual:@"waiting"]) return [coverage stringByAppendingString:@"，未连接"];
        if ([evidence isEqual:@"sizeBlocked"]) return [coverage stringByAppendingString:@"，尺寸不符"];
        return coverage;
    }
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

static NSString *NMCheckedFinding(NSDictionary *record) {
    NSString *finding=record[@"finding"];
    return [finding isKindOfClass:NSString.class] && [NMVisualFindingChoices(record) containsObject:finding]
        ? finding : NMVisualFindingPending;
}

// Only registered effects, unique scopes and completed trials are visible
// to the review table, the target chooser and the limited share projection.
NSArray<NSDictionary *> *NMVisualReviewEntries(NSDictionary *review, NSString *identifier) {
    if (![review isKindOfClass:NSDictionary.class] || ![review[@"records"] isKindOfClass:NSDictionary.class] ||
        ![identifier isKindOfClass:NSString.class] || !NMVisualFeatureBits()[identifier]) return @[];
    NSDictionary *latest=review[@"records"][identifier];
    if (!latest) return @[];
    NSDictionary *extra=review[@"siblings"];
    NSArray *siblings=[extra isKindOfClass:NSDictionary.class] ? extra[identifier] : nil;
    if (![siblings isKindOfClass:NSArray.class]) siblings=@[];
    NSMutableArray *result=[NSMutableArray array];
    NSMutableSet *names=[NSMutableSet set];
    BOOL hasGroup=NO;
    NSUInteger previous=NSUIntegerMax;
    NMVisualEffects effect=(NMVisualEffects)NMVisualFeatureBits()[identifier].unsignedIntegerValue;
    for (NSUInteger i=0;i<=MIN(siblings.count,NMVisualReviewClassLimit);i++) {
        NSDictionary *entry=i ? siblings[i-1] : latest;
        if (![entry isKindOfClass:NSDictionary.class] || ![entry[@"identifier"] isEqual:identifier] ||
            !NMUnsignedCount(entry[@"generation"]) || !NMVisualFindingChoices(entry).count) continue;
        NSUInteger token=[entry[@"generation"] unsignedIntegerValue];
        if (!token || token>=previous) continue;
        NSString *name=entry[@"targetClass"];
        if ([entry[@"singleClass"] isEqual:@YES]) {
            if (!(NMVisualScope(NMVisualRoleForClassName(name)) & effect) ||
                [names containsObject:name] || names.count>=NMVisualReviewClassLimit) continue;
            [names addObject:name];
        } else {
            if (hasGroup || name || ![entry[@"singleClass"] isEqual:@NO]) continue;
            hasGroup=YES;
        }
        previous=token;
        [result addObject:entry];
    }
    return [result copy];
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

@implementation NMVisualReviewList {
    BOOL _canShare;
}

- (instancetype)initWithReview:(NSDictionary *)review filter:(NMVisualReviewFilter)filter {
    self=[super init];
    if (!self || ![review isKindOfClass:NSDictionary.class] || filter>NMVisualReviewFilterIssues) return nil;
    NSMutableArray *rows=[NSMutableArray array];
    NSUInteger completed=0, reviewed=0, issues=0;
    NSArray *identifiers=NMVisualReviewIdentifiers();
    for (NSString *key in identifiers) {
        NSArray *entries=NMVisualReviewEntries(review,key);
        if (!entries.count && filter==NMVisualReviewFilterAll) {
            [rows addObject:@{@"identifier":key}];
            continue;
        }
        BOOL counted=NO;
        for (NSDictionary *record in entries) {
            NSString *finding=NMCheckedFinding(record);
            BOOL pending=[finding isEqual:NMVisualFindingPending];
            BOOL problem=!pending && ![finding isEqual:NMVisualFindingNormal];
            if (filter==NMVisualReviewFilterPending && !pending) continue;
            if (filter==NMVisualReviewFilterIssues && !problem) continue;
            if (!counted) { completed++; counted=YES; }
            if (!pending) reviewed++;
            if (problem) issues++;
            _recordCount++;
            if (![finding isEqual:record[@"finding"]]) {
                NSMutableDictionary *safe=[record mutableCopy];
                safe[@"finding"]=finding;
                [rows addObject:[safe copy]];
            } else [rows addObject:record];
        }
    }
    _rows=[rows copy];
    _canShare=[review[@"running"] isEqual:@NO] && _recordCount>0;
    if (filter!=NMVisualReviewFilterAll) {
        NSString *scope=filter==NMVisualReviewFilterPending ? @"待核对" : @"异常";
        _summary=[NSString stringWithFormat:@"%@ %lu 条 · 涉及 %lu 项效果",
            scope,(unsigned long)_recordCount,(unsigned long)completed];
    } else if (_recordCount>completed) {
        _summary=[NSString stringWithFormat:@"效果 %lu/%lu · 记录 %lu · 已核对 %lu · 异常 %lu",
            (unsigned long)completed,(unsigned long)identifiers.count,(unsigned long)_recordCount,
            (unsigned long)reviewed,(unsigned long)issues];
    } else {
        _summary=[NSString stringWithFormat:@"已预览 %lu/%lu · 已核对 %lu · 异常 %lu",
            (unsigned long)completed,(unsigned long)identifiers.count,
            (unsigned long)reviewed,(unsigned long)issues];
    }
    return self;
}

- (NSString *)reportWithTitles:(NSDictionary<NSString *,NSString *> *)titles environment:(NSDictionary *)environment {
    if (!_canShare) return nil;
    NSMutableArray *lines=[NSMutableArray array];
    // Only the rows in the selected filter. No runtime names, missing-class
    // list, approval evidence, timestamps or arbitrary metadata are emitted.
    for (NSDictionary *record in self.rows) {
        if (!record[@"generation"]) continue;
        NSString *identifier=record[@"identifier"];
        NSString *title=titles[identifier] ?: identifier;
        [lines addObject:[NSString stringWithFormat:@"%@：%@\n  %@ · %@ · %@ · %@",
            title,NMVisualFindingTitle(record[@"finding"]),NMVisualReviewScopeText(record),
            NMVisualElapsedText(record),NMVisualPreviewEndText(record),NMVisualEvidenceSummary(record)]];
    }
    if (!lines.count) return nil;
    NSString *runtime=[environment[@"simulator"] isEqual:@YES] ? @"模拟器" : @"设备";
    return [NSString stringWithFormat:
        @"NCMEnhance 视觉预览记录 · %@\n构建 %@ · %@\n客户端 %@ (%@) · iOS %@\n%@\n\n%@\n\n"
         @"单类与整组分别保留最近一次结果。编号仅用于本次核对。挂载不代表可见。",
        runtime,NMVersion(environment[@"pluginBuild"]),NMShortCommit(environment[@"commit"]),
        NMVersion(environment[@"appVersion"]),NMVersion(environment[@"appBuild"]),
        NMVersion(environment[@"systemVersion"]),self.summary,[lines componentsJoinedByString:@"\n"]];
}
@end

NSString *NMVisualReviewSummary(NSDictionary *review) {
    return [[NMVisualReviewList alloc] initWithReview:review filter:NMVisualReviewFilterAll].summary;
}

NSString *NMVisualReviewReport(NSDictionary *review, NSDictionary<NSString *,NSString *> *titles,
                               NSDictionary *environment) {
    NMVisualReviewList *list=[[NMVisualReviewList alloc] initWithReview:review filter:NMVisualReviewFilterAll];
    return [list reportWithTitles:titles environment:environment];
}
