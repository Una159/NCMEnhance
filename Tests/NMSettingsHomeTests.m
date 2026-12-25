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
        Check(sections.count==NMSettingsHomeSectionTitles().count,@"section titles");
        Check([sections[0] count]==7 && [sections[1] count]==1,@"seven categories and one about row");
        NSArray *actions=@[@(NMSettingsHomeActionExperience),@(NMSettingsHomeActionCleanup),
            @(NMSettingsHomeActionInterface),@(NMSettingsHomeActionPlayback),
            @(NMSettingsHomeActionPersonalization),@(NMSettingsHomeActionDiagnostics),
            @(NMSettingsHomeActionConfiguration)];
        for (NSUInteger i=0;i<actions.count;i++) {
            NMSettingsHomeItem *item=NMSettingsHomeItemAt(0,i);
            Check(item.action==[actions[i] integerValue] &&
                  [item.title isEqual:NMSettingsPanelTitle(item.action)] &&
                  !item.symbol.length && !item.detail.length,@"text-only home destination");
        }
        Check(NMSettingsHomeItemAt(1,0).action==NMSettingsHomeActionAbout,@"about only at bottom");
        Check(!NMSettingsHomeItemAt(-1,0) && !NMSettingsHomeItemAt(99,0) && !NMSettingsHomeItemAt(0,99),@"bounds");
        CheckPageMetrics();
        NSLog(@"Settings home tests passed");
    }
    return 0;
}
