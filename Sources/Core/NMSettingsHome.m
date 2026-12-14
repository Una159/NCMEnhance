#import "NMSettingsHome.h"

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
    return @[@"功能设置",@"高级功能",@"配置管理"];
}
NSArray<NSArray<NMSettingsHomeItem *> *> *NMSettingsHomeSections(void) {
    static NSArray *sections; static dispatch_once_t once;
    dispatch_once(&once,^{
        sections=@[
          @[NMHomeItem(@"体验功能",@"sparkles",@"",NMSettingsHomeActionExperience),
            NMHomeItem(@"界面功能",@"rectangle.3.group",@"",NMSettingsHomeActionInterface)],
          @[NMHomeItem(@"运行诊断",@"stethoscope",@"运行状态与诊断工具",NMSettingsHomeActionDiagnostics)],
          @[NMHomeItem(@"导出插件配置",@"square.and.arrow.up",@"备份插件功能开关",NMSettingsHomeActionExport),
            NMHomeItem(@"导入插件配置",@"square.and.arrow.down",@"从备份恢复功能开关",NMSettingsHomeActionImport),
            NMHomeItem(@"恢复默认开关",@"arrow.counterclockwise",@"将插件功能开关恢复初始状态",NMSettingsHomeActionReset),
            NMHomeItem(@"撤销上次配置更改",@"arrow.uturn.backward",@"撤销本次运行中最近一次导入或恢复默认",NMSettingsHomeActionUndo)]
        ];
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
