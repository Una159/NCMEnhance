#import "NMSettingsDataSource.h"
#import "../Core/NMSettingsSearch.h"

@interface NMSettingsItem ()
@property(nonatomic,assign,readwrite) NMSettingsItemKind kind;
@property(nonatomic,copy,readwrite) NSString *title;
@property(nonatomic,copy,readwrite) NSString *detail;
@property(nonatomic,strong,readwrite) NMFeatureDescriptor *feature;
@end

@implementation NMSettingsItem
+ (instancetype)featureItem:(NMFeatureDescriptor *)feature {
    NMSettingsItem *item=[NMSettingsItem new];
    item.kind=NMSettingsItemKindFeature;
    item.title=feature.title ?: @"";
    item.detail=feature.featureDescription ?: @"";
    item.feature=feature;
    return item;
}
+ (instancetype)actionItem:(NMSettingsItemKind)kind title:(NSString *)title detail:(NSString *)detail {
    NMSettingsItem *item=[NMSettingsItem new];
    item.kind=kind;
    item.title=title ?: @"";
    item.detail=detail ?: @"";
    return item;
}
@end

@interface NMSettingsSection ()
@property(nonatomic,copy,readwrite) NSString *identifier;
@property(nonatomic,copy,readwrite) NSString *title;
@property(nonatomic,copy,readwrite) NSString *footer;
@property(nonatomic,copy,readwrite) NSArray<NMSettingsItem *> *items;
@end

@implementation NMSettingsSection
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title footer:(NSString *)footer items:(NSArray<NMSettingsItem *> *)items {
    self=[super init];
    if(!self)return nil;
    _identifier=[identifier copy] ?: @"";
    _title=[title copy] ?: @"";
    _footer=[footer copy] ?: @"";
    _items=[items copy] ?: @[];
    return self;
}
@end

@interface NMSettingsDataSource ()
@property(nonatomic,copy,readwrite) NSArray<NMSettingsSection *> *sections;
@property(nonatomic,copy,readwrite) NSString *query;
@property(nonatomic,copy) NSArray<NMSettingsSection *> *allSections;
@property(nonatomic,assign,readwrite) NMFeatureCategory selectedCategory;
@property(nonatomic,assign,readwrite) NMSettingsFeatureFilter featureFilter;
@end

@implementation NMSettingsDataSource
- (instancetype)init {
    self=[super init];
    if(self){_selectedCategory=NMFeatureCategoryExperience;[self reload];}
    return self;
}

- (void)reload {
    NSMutableArray *featureItems=[NSMutableArray array];
    for(NMFeatureDescriptor *feature in NMAllFeatures()) {
        if(feature.category==self.selectedCategory)[featureItems addObject:[NMSettingsItem featureItem:feature]];
    }

    NMSettingsSection *experience=[[NMSettingsSection alloc]
        initWithIdentifier:@"experience"
        title:NMFeatureCategoryTitle(self.selectedCategory)
        footer:@"功能按宿主能力启用；不会修改会员、支付、账号或内容权限。"
        items:featureItems];

    NMSettingsSection *statistics=[[NMSettingsSection alloc]
        initWithIdentifier:@"statistics"
        title:@"运行统计"
        footer:@"仅统计当前网易云进程中 NCMEnhance 实际处理的界面，不上传数据。"
        items:@[[NMSettingsItem actionItem:NMSettingsItemKindExperienceStatistics title:@"广告与弹窗清理统计" detail:@"查看各 Runtime Class 的实际命中次数"]]];

    NSArray *engineeringItems=@[
        [NMSettingsItem actionItem:NMSettingsItemKindDiagnostics title:@"运行状态" detail:@"宿主、设备、Runtime 类与功能状态"],
        [NMSettingsItem actionItem:NMSettingsItemKindRuntimeInspector title:@"Runtime 能力" detail:@"查看设置控制器、Cell、Frame 等组件能力"],
        [NMSettingsItem actionItem:NMSettingsItemKindSelfCheck title:@"工程自检" detail:@"检查宿主、功能注册、原生组件和运行环境"],
        [NMSettingsItem actionItem:NMSettingsItemKindSettingsProbe title:@"设置宿主探测" detail:@"扫描网易云设置页真实视图层级和可见 Cell"],
        [NMSettingsItem actionItem:NMSettingsItemKindLifecycle title:@"宿主生命周期" detail:@"查看设置控制器出现、消失与视图层级变化"],
        [NMSettingsItem actionItem:NMSettingsItemKindBridgeEvidence title:@"Bridge Evidence" detail:@"查看原生 Cell、Model、Selector 与 ABI 验证证据"],
        [NMSettingsItem actionItem:NMSettingsItemKindContractVerification title:@"原生入口验证" detail:@"检查当前 Runtime 契约是否达到安全插入条件"],
        [NMSettingsItem actionItem:NMSettingsItemKindExportNativeVerification title:@"导出原生入口验证报告" detail:@"生成最小化真机验证报告用于版本适配"],
        [NMSettingsItem actionItem:NMSettingsItemKindInterfaceVerification title:@"主界面组件验证" detail:@"查看稳定 Runtime 候选并记录真机批准状态"],
        [NMSettingsItem actionItem:NMSettingsItemKindEventLog title:@"事件记录" detail:@"查看本次进程中的插件运行事件"],
        [NMSettingsItem actionItem:NMSettingsItemKindExportJSON title:@"导出诊断 JSON" detail:@"生成结构化兼容性与 Bridge 快照"],
        [NMSettingsItem actionItem:NMSettingsItemKindExportReport title:@"导出完整报告" detail:@"合并快照、Bridge Evidence、事件与运行日志"],
        [NMSettingsItem actionItem:NMSettingsItemKindExportConfiguration title:@"导出插件配置" detail:@"备份插件功能开关，不包含账号与诊断日志"],
        [NMSettingsItem actionItem:NMSettingsItemKindImportConfiguration title:@"导入插件配置" detail:@"预览并恢复已导出的插件开关"],
        [NMSettingsItem actionItem:NMSettingsItemKindResetConfiguration title:@"恢复默认开关" detail:@"恢复插件功能的初始开关状态"],
        [NMSettingsItem actionItem:NMSettingsItemKindUndoConfiguration title:@"撤销上次配置更改" detail:@"撤销本次运行中最近一次导入或恢复默认"]
    ];
    NMSettingsSection *engineering=[[NMSettingsSection alloc]
        initWithIdentifier:@"engineering"
        title:@"工程诊断"
        footer:@"用于网易云版本适配、Runtime 契约验证与真机问题定位。"
        items:engineeringItems];

    NMSettingsSection *about=[[NMSettingsSection alloc]
        initWithIdentifier:@"about"
        title:@"关于"
        footer:@"NCMEnhance 专注于网易云音乐客户端体验增强与兼容性工程。"
        items:@[[NMSettingsItem actionItem:NMSettingsItemKindAbout title:@"项目状态与开源信息" detail:@"版本、开发阶段、兼容性、Release Gate、License 与源码"]]];

    if(self.selectedCategory==NMFeatureCategoryExperience) self.allSections=@[experience,statistics,about];
    else if(self.selectedCategory==NMFeatureCategoryInterface) self.allSections=@[experience,about];
    else self.allSections=@[experience,engineering,about];
    [self applySearchQuery:self.query ?: @""];
}

- (void)applyFeatureCategory:(NMFeatureCategory)category {
    self.selectedCategory=category;
    [self reload];
}

- (BOOL)enabledOnly {
    return self.featureFilter==NMSettingsFeatureFilterEnabled;
}

- (void)applyEnabledOnly:(BOOL)enabledOnly {
    [self applyFeatureFilter:enabledOnly ? NMSettingsFeatureFilterEnabled : NMSettingsFeatureFilterAll];
}

- (void)applyFeatureFilter:(NMSettingsFeatureFilter)filter {
    self.featureFilter=filter<=NMSettingsFeatureFilterReady ? filter : NMSettingsFeatureFilterAll;
    [self applySearchQuery:self.query ?: @""];
}

- (BOOL)itemMatchesFeatureFilter:(NMSettingsItem *)item {
    if (self.featureFilter==NMSettingsFeatureFilterAll) return YES;
    if (item.kind!=NMSettingsItemKindFeature || !item.feature) return NO;
    switch (self.featureFilter) {
        case NMSettingsFeatureFilterAll: return YES;
        case NMSettingsFeatureFilterEnabled: return NMFeatureIsEnabled(item.feature);
        case NMSettingsFeatureFilterDisabled: return !NMFeatureIsEnabled(item.feature);
        case NMSettingsFeatureFilterUnavailable: return item.feature.availability==NMFeatureAvailabilityUnavailable;
        case NMSettingsFeatureFilterObserved: return item.feature.availability==NMFeatureAvailabilityObserved;
        case NMSettingsFeatureFilterReady: return item.feature.availability==NMFeatureAvailabilityReady;
    }
    return NO;
}

- (void)applySearchQuery:(NSString *)query {
    self.query=[query copy] ?: @"";
    NSArray<NSString *> *terms=NMSettingsSearchTerms(self.query);
    if(!terms.count && self.featureFilter==NMSettingsFeatureFilterAll) {
        self.sections=self.allSections;
        return;
    }

    NSMutableArray *filteredSections=[NSMutableArray array];
    for(NMSettingsSection *section in self.allSections) {
        NSMutableArray *filteredItems=[NSMutableArray array];
        for(NMSettingsItem *item in section.items) {
            if (![self itemMatchesFeatureFilter:item]) continue;
            NSArray<NSString *> *fields=@[section.title ?: @"",item.title ?: @"",item.detail ?: @"",item.feature.identifier ?: @""];
            if (NMSettingsSearchMatches(terms,fields)) [filteredItems addObject:item];
        }
        if(filteredItems.count) {
            NMSettingsSection *filtered=[[NMSettingsSection alloc]
                initWithIdentifier:section.identifier
                title:section.title
                footer:section.footer
                items:filteredItems];
            [filteredSections addObject:filtered];
        }
    }
    self.sections=filteredSections;
}

- (NMSettingsSection *)sectionAtIndex:(NSInteger)section {
    if(section<0 || section>=(NSInteger)self.sections.count)return nil;
    return self.sections[(NSUInteger)section];
}
- (NMSettingsItem *)itemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.length<2) return nil;
    NSUInteger sectionIndex=[indexPath indexAtPosition:0];
    NSUInteger rowIndex=[indexPath indexAtPosition:1];
    if (sectionIndex>=self.sections.count) return nil;
    NMSettingsSection *section=self.sections[sectionIndex];
    if (rowIndex>=section.items.count) return nil;
    return section.items[rowIndex];
}
@end
