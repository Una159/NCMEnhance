#import "NMSettingsRuntimeDrift.h"

@interface NMSettingsDriftReport ()
@property(nonatomic,assign,readwrite) NMSettingsDriftSeverity severity;
@property(nonatomic,assign,readwrite) BOOL hostChanged;
@property(nonatomic,assign,readwrite) BOOL containerChanged;
@property(nonatomic,assign,readwrite) BOOL listTechnologyChanged;
@property(nonatomic,assign,readwrite) BOOL nativeCellSetChanged;
@property(nonatomic,assign,readwrite) BOOL runtimeClassSetChanged;
@property(nonatomic,assign,readwrite) NSInteger viewCountDelta;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *signals;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *risks;
@property(nonatomic,copy,readwrite) NSDictionary *rawDiff;
@end

@implementation NMSettingsDriftReport
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"severity": NMSettingsDriftSeverityTitle(self.severity),
        @"hostChanged": @(self.hostChanged),
        @"containerChanged": @(self.containerChanged),
        @"listTechnologyChanged": @(self.listTechnologyChanged),
        @"nativeCellSetChanged": @(self.nativeCellSetChanged),
        @"runtimeClassSetChanged": @(self.runtimeClassSetChanged),
        @"viewCountDelta": @(self.viewCountDelta),
        @"signals": self.signals ?: @[],
        @"risks": self.risks ?: @[],
        @"rawDiff": self.rawDiff ?: @{}
    };
}
@end

static BOOL NMArrayHasItems(id value) {
    return [value isKindOfClass:NSArray.class] && [(NSArray *)value count]>0;
}

NMSettingsDriftReport *NMEvaluateSettingsRuntimeDrift(NMSettingsRuntimeInventory *older,
                                                       NMSettingsRuntimeInventory *newer) {
    NMSettingsDriftReport *report=[NMSettingsDriftReport new];
    if(!older || !newer) {
        report.severity=NMSettingsDriftSeverityNone;
        report.signals=@[@"insufficient inventory history"];
        report.risks=@[];
        report.rawDiff=@{};
        return report;
    }

    NSDictionary *diff=NMSettingsRuntimeInventoryDiff(older,newer);
    report.rawDiff=diff ?: @{};
    report.hostChanged=[diff[@"hostChanged"] boolValue];
    report.containerChanged=[diff[@"containerChanged"] boolValue];
    report.listTechnologyChanged=[diff[@"tableViewChanged"] boolValue] ||
                                 [diff[@"collectionViewChanged"] boolValue];
    report.nativeCellSetChanged=NMArrayHasItems(diff[@"addedVisibleCells"]) ||
                                NMArrayHasItems(diff[@"removedVisibleCells"]);
    report.runtimeClassSetChanged=NMArrayHasItems(diff[@"addedRuntimeClasses"]) ||
                                  NMArrayHasItems(diff[@"removedRuntimeClasses"]);
    report.viewCountDelta=[diff[@"viewCountDelta"] integerValue];

    NSMutableArray *signals=[NSMutableArray array];
    NSMutableArray *risks=[NSMutableArray array];
    NSUInteger score=0;

    if(report.hostChanged) {
        score+=5;
        [signals addObject:@"settings host controller changed"];
        [risks addObject:@"controller hook and lifecycle assumptions require revalidation"];
    }
    if(report.containerChanged) {
        score+=4;
        [signals addObject:@"root settings container class changed"];
        [risks addObject:@"native entry placement contract may have moved"];
    }
    if(report.listTechnologyChanged) {
        score+=5;
        [signals addObject:@"table/collection technology changed"];
        [risks addObject:@"section and item data-source contract requires full revalidation"];
    }
    if(report.nativeCellSetChanged) {
        score+=3;
        [signals addObject:@"visible native settings cell set changed"];
        [risks addObject:@"cell initializer/model mapping may no longer be valid"];
    }
    if(report.runtimeClassSetChanged) {
        score+=3;
        [signals addObject:@"resolved settings runtime class set changed"];
        [risks addObject:@"runtime class and selector contracts require revalidation"];
    }

    NSInteger absoluteDelta=labs(report.viewCountDelta);
    if(absoluteDelta>=80) {
        score+=2;
        [signals addObject:[NSString stringWithFormat:@"large hierarchy delta=%ld",(long)report.viewCountDelta]];
    } else if(absoluteDelta>=25) {
        score+=1;
        [signals addObject:[NSString stringWithFormat:@"moderate hierarchy delta=%ld",(long)report.viewCountDelta]];
    }

    if(score>=8) report.severity=NMSettingsDriftSeverityHigh;
    else if(score>=4) report.severity=NMSettingsDriftSeverityMedium;
    else if(score>0) report.severity=NMSettingsDriftSeverityLow;
    else report.severity=NMSettingsDriftSeverityNone;

    if(!signals.count) [signals addObject:@"no material settings runtime drift observed"];
    report.signals=signals;
    report.risks=risks;
    return report;
}

NSDictionary *NMSettingsRuntimeDriftSummary(void) {
    NSArray<NMSettingsRuntimeInventory *> *recent=NMRecentSettingsRuntimeInventories(2);
    if(recent.count<2) {
        return @{@"available":@NO,
                 @"severity":NMSettingsDriftSeverityTitle(NMSettingsDriftSeverityNone),
                 @"reason":@"at least two runtime inventories are required"};
    }
    NMSettingsDriftReport *report=NMEvaluateSettingsRuntimeDrift(recent[1],recent[0]);
    NSMutableDictionary *result=[[report dictionaryRepresentation] mutableCopy];
    result[@"available"]=@YES;
    return result;
}

NSString *NMSettingsDriftSeverityTitle(NMSettingsDriftSeverity severity) {
    switch(severity) {
        case NMSettingsDriftSeverityNone:return @"none";
        case NMSettingsDriftSeverityLow:return @"low";
        case NMSettingsDriftSeverityMedium:return @"medium";
        case NMSettingsDriftSeverityHigh:return @"high";
    }
    return @"unknown";
}
