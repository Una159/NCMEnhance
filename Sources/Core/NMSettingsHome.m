#import "NMSettingsHome.h"
#include <math.h>
#include <string.h>

@interface NMSettingsHomeItem ()
@property(nonatomic,copy,readwrite) NSString *title;
@property(nonatomic,copy,readwrite) NSString *symbol;
@property(nonatomic,copy,readwrite) NSString *detail;
@property(nonatomic,assign,readwrite) NMSettingsHomeAction action;
@end
@implementation NMSettingsHomeItem
@end

static NMSettingsHomeItem *NMHomeItem(NSString *title,NSString *symbol,NSString *detail,NMSettingsHomeAction action) {
    NMSettingsHomeItem *item=[NMSettingsHomeItem new];
    item.title=title; item.symbol=symbol; item.detail=detail; item.action=action;
    return item;
}
NSArray<NSString *> *NMSettingsHomeSectionTitles(void) {
    return @[@"净化",@"外观与播放",@"工具",@""];
}
NSArray<NSArray<NMSettingsHomeItem *> *> *NMSettingsHomeSections(void) {
    static NSArray *sections; static dispatch_once_t once;
    dispatch_once(&once,^{
        NSArray *groups=@[
            @[@(NMSettingsHomeActionExperience),@(NMSettingsHomeActionCleanup)],
            @[@(NMSettingsHomeActionInterface),@(NMSettingsHomeActionPlayback),@(NMSettingsHomeActionPersonalization)],
            @[@(NMSettingsHomeActionDiagnostics),@(NMSettingsHomeActionConfiguration),@(NMSettingsHomeActionLaboratory)],
            @[@(NMSettingsHomeActionAbout)]];
        NSMutableArray *result=[NSMutableArray array];
        for (NSArray *actions in groups) {
            NSMutableArray *rows=[NSMutableArray array];
            for (NSNumber *value in actions) {
                NMSettingsHomeAction action=value.integerValue;
                [rows addObject:NMHomeItem(NMSettingsPanelTitle(action),@"",@"",action)];
            }
            [result addObject:[rows copy]];
        }
        sections=[result copy];
    });
    return sections;
}
NMSettingsHomeItem *NMSettingsHomeItemAt(NSInteger section,NSInteger row) {
    NSArray *sections=NMSettingsHomeSections();
    if (section<0 || (NSUInteger)section>=sections.count) return nil;
    NSArray *items=sections[(NSUInteger)section];
    if (row<0 || (NSUInteger)row>=items.count) return nil;
    return items[(NSUInteger)row];
}

typedef struct {
    NSUInteger count;
    double lastMilliseconds;
    double peakMilliseconds;
} NMPageSample;

static NSDictionary *NMPageSummary(NMPageSample sample) {
    return @{@"count":@(sample.count), @"lastMs":@(round(sample.lastMilliseconds*100)/100),
             @"maxMs":@(round(sample.peakMilliseconds*100)/100)};
}

static NSString *NMPageTimingText(NSDictionary *sample) {
    if (![sample[@"count"] unsignedIntegerValue]) return @"未采样";
    return [NSString stringWithFormat:@"%.2f / %.2f ms",
        [sample[@"lastMs"] doubleValue],[sample[@"maxMs"] doubleValue]];
}

@implementation NMSettingsPageMetrics {
    NMPageSample _samples[NMSettingsPageCount][NMSettingsMeasurementCount];
}

+ (instancetype)shared {
    static NMSettingsPageMetrics *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance=[NMSettingsPageMetrics new]; });
    return instance;
}

- (void)record:(NMSettingsMeasurement)measurement page:(NMSettingsPage)page seconds:(NSTimeInterval)seconds {
    if (page>=NMSettingsPageCount || measurement>=NMSettingsMeasurementCount ||
        !isfinite(seconds) || seconds<0 || !isfinite(seconds*100000.0)) return;
    @synchronized (self) {
        NMPageSample *sample=&_samples[page][measurement];
        sample->count++;
        sample->lastMilliseconds=seconds*1000.0;
        sample->peakMilliseconds=MAX(sample->peakMilliseconds,sample->lastMilliseconds);
    }
}

- (NSArray<NSDictionary *> *)snapshot {
    NMPageSample samples[NMSettingsPageCount][NMSettingsMeasurementCount];
    @synchronized (self) {
        memcpy(samples,_samples,sizeof(samples));
    }
    NSArray *keys=@[@"home",@"experience",@"interface",@"diagnostics"];
    NSArray *titles=@[@"插件首页",@"体验功能",@"界面功能",@"运行诊断"];
    NSMutableArray *pages=[NSMutableArray array];
    for (NSUInteger i=0;i<NMSettingsPageCount;i++) {
        NMPageSample *row=samples[i];
        BOOL present=NO;
        for (NSUInteger j=0;j<NMSettingsMeasurementCount;j++) {
            if (row[j].count) { present=YES; break; }
        }
        if (!present) continue;
        [pages addObject:@{
            @"page":keys[i], @"title":titles[i],
            @"setup":NMPageSummary(row[NMSettingsMeasurementSetup]),
            @"appearance":NMPageSummary(row[NMSettingsMeasurementAppearance]),
            @"filter":NMPageSummary(row[NMSettingsMeasurementFilter]),
            @"reload":NMPageSummary(row[NMSettingsMeasurementReload])
        }];
    }
    return [pages copy];
}

+ (NSString *)detailForPage:(NSDictionary *)page {
    return [NSString stringWithFormat:@"显示 %@ 次 · 整表刷新 %@ 次\n初始化 %@\n显示（含转场）%@\n搜索与筛选 %@",
        page[@"appearance"][@"count"] ?: @0, page[@"reload"][@"count"] ?: @0,
        NMPageTimingText(page[@"setup"]), NMPageTimingText(page[@"appearance"]),
        NMPageTimingText(page[@"filter"])];
}
@end
