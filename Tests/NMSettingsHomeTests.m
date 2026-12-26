#import <Foundation/Foundation.h>
#import "../Sources/Core/NMSettingsHome.h"
#include <stdlib.h>
#include <math.h>
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
static void CheckPageMetrics(void) {
    NMSettingsPageMetrics *metrics=[NMSettingsPageMetrics new];
    Check(!metrics.snapshot.count,@"only shown pages are reported");
    [metrics record:NMSettingsMeasurementSetup page:NMSettingsPageCount seconds:1];
    [metrics record:NMSettingsMeasurementCount page:NMSettingsPageHome seconds:1];
    [metrics record:NMSettingsMeasurementFilter page:NMSettingsPageExperience seconds:-1];
    [metrics record:NMSettingsMeasurementFilter page:NMSettingsPageHome seconds:NAN];
    [metrics record:NMSettingsMeasurementFilter page:NMSettingsPageHome seconds:INFINITY];
    Check(!metrics.snapshot.count,@"invalid samples ignored");
    [metrics record:NMSettingsMeasurementSetup page:NMSettingsPageHome seconds:0.0155];
    NSArray<NSDictionary *> *before=[metrics snapshot];
    [metrics record:NMSettingsMeasurementSetup page:NMSettingsPageHome seconds:0.002];
    [metrics record:NMSettingsMeasurementAppearance page:NMSettingsPageHome seconds:0.32];
    [metrics record:NMSettingsMeasurementReload page:NMSettingsPageHome seconds:0];
    [metrics record:NMSettingsMeasurementFilter page:NMSettingsPageInterface seconds:0.004];
    NSArray<NSDictionary *> *after=[metrics snapshot];
    Check([before[0][@"setup"][@"count"] isEqual:@1],@"earlier snapshot unchanged");
    Check(after.count==2 && [after[0][@"page"] isEqual:@"home"] &&
          [after[1][@"page"] isEqual:@"interface"],@"page ordering");
    Check([after[0][@"setup"][@"lastMs"] isEqual:@2] &&
          [after[0][@"setup"][@"maxMs"] isEqual:@15.5],@"last and peak in milliseconds");
    Check([after[0][@"appearance"][@"lastMs"] isEqual:@320],@"appearance timing kept separate");
    Check([after[0][@"reload"][@"count"] isEqual:@1],@"zero duration counts as one explicit reload");
    Check([after[0][@"filter"][@"count"] isEqual:@0],@"page isolation");
    Check([[NMSettingsPageMetrics detailForPage:after[0]] containsString:@"未采样"],@"no fabricated timing");
    Check([NSJSONSerialization isValidJSONObject:after],@"page metrics can be exported");
    dispatch_apply(128,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t i) {
        [metrics record:NMSettingsMeasurementFilter page:NMSettingsPageDiagnostics seconds:i/1000.0];
        if (!(i%8)) (void)[metrics snapshot];
    });
    NSDictionary *last=metrics.snapshot.lastObject;
    Check([last[@"filter"][@"count"] isEqual:@128] && [last[@"filter"][@"maxMs"] isEqual:@127],
          @"concurrent snapshots preserve all samples");
}

int main(void) {
    @autoreleasepool {
        NSArray *sections=NMSettingsHomeSections();
        Check([NMSettingsHomeSectionTitles() isEqual:@[@"净化",@"外观与播放",@"工具",@""]],@"quiet native section headings");
        Check(sections.count==4 && [sections[0] count]==2 && [sections[1] count]==3 &&
              [sections[2] count]==3 && [sections[3] count]==1,@"three purposeful groups plus about");
        NSArray *actions=@[@(NMSettingsHomeActionExperience),@(NMSettingsHomeActionCleanup),
            @(NMSettingsHomeActionInterface),@(NMSettingsHomeActionPlayback),
            @(NMSettingsHomeActionPersonalization),@(NMSettingsHomeActionDiagnostics),
            @(NMSettingsHomeActionConfiguration),@(NMSettingsHomeActionLaboratory),@(NMSettingsHomeActionAbout)];
        NSUInteger position=0;
        for (NSUInteger section=0;section<sections.count;section++)
            for (NSUInteger row=0;row<[sections[section] count];row++) {
                NMSettingsHomeItem *item=NMSettingsHomeItemAt(section,row);
                Check(item.action==[actions[position++] integerValue] &&
                      [item.title isEqual:NMSettingsPanelTitle(item.action)] &&
                      !item.symbol.length && !item.detail.length,@"text-only home destination");
            }
        Check(position==actions.count && NMSettingsHomeItemAt(3,0).action==NMSettingsHomeActionAbout,@"about only at bottom");
        Check(!NMSettingsHomeItemAt(-1,0) && !NMSettingsHomeItemAt(99,0) && !NMSettingsHomeItemAt(0,99),@"bounds");
        CheckPageMetrics();
        NSLog(@"Settings home tests passed");
    }
    return 0;
}
