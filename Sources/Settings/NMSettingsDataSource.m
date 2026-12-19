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
@property(nonatomic,copy) NSArray<NSString *> *appliedTerms;
@property(nonatomic,assign,readwrite) NMFeatureCategory selectedCategory;
@property(nonatomic,assign,readwrite) NMSettingsFeatureFilter featureFilter;
@property(nonatomic,assign) BOOL globalScope;
- (instancetype)initWithCategory:(NMFeatureCategory)category global:(BOOL)global;
@end

// Action rows contain no live switch values. Share their immutable metadata,
// but never share query, selected scope or a filtered list across controllers.
static NMSettingsSection *NMEngineeringSection(void) {
    static NMSettingsSection *section;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NSArray *engineeringItems=@[
            [NMSettingsItem actionItem:NMSettingsItemKindDiagnostics title:@"运行状态" detail:@"查看插件页面耗时、刷新次数、运行环境与功能状态"],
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
            [NMSettingsItem actionItem:NMSettingsItemKindImportConfiguration title:@"导入插件配置" detail:@"从备份预览并恢复插件开关"],
            [NMSettingsItem actionItem:NMSettingsItemKindResetConfiguration title:@"恢复默认开关" detail:@"恢复插件功能的初始开关状态"],
            [NMSettingsItem actionItem:NMSettingsItemKindUndoConfiguration title:@"撤销上次配置更改" detail:@"撤销本次运行中最近一次批量开关更改"]
        ];
        section=[[NMSettingsSection alloc] initWithIdentifier:@"engineering" title:@"工程诊断"
            footer:@"用于网易云版本适配、Runtime 契约验证与真机问题定位。" items:engineeringItems];
    });
    return section;
}

static NMSettingsSection *NMStatisticsSection(void) {
    static NMSettingsSection *section;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NMSettingsItem *stats=[NMSettingsItem actionItem:NMSettingsItemKindExperienceStatistics
            title:@"广告与弹窗清理统计" detail:@"查看各 Runtime Class 的实际命中次数"];
        section=[[NMSettingsSection alloc] initWithIdentifier:@"statistics" title:@"运行统计"
            footer:@"仅统计当前网易云进程中 NCMEnhance 实际处理的界面，不上传数据。" items:@[stats]];
    });
    return section;
}

static NMSettingsSection *NMAboutSection(void) {
    static NMSettingsSection *section;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NMSettingsItem *about=[NMSettingsItem actionItem:NMSettingsItemKindAbout
            title:@"项目状态与开源信息" detail:@"版本、开发阶段、兼容性、Release Gate、License 与源码"];
        section=[[NMSettingsSection alloc] initWithIdentifier:@"about" title:@"关于"
            footer:@"NCMEnhance 专注于网易云音乐客户端体验增强与兼容性工程。" items:@[about]];
    });
    return section;
}

static NSString *NMCategorySectionIdentifier(NMFeatureCategory category) {
    switch (category) {
        case NMFeatureCategoryExperience: return @"experience";
        case NMFeatureCategoryInterface: return @"interface";
        case NMFeatureCategoryDiagnostics: return @"diagnosticFeatures";
    }
    return @"other";
}

static BOOL NMSameRows(NSArray<NMSettingsSection *> *previous,NSArray<NMSettingsSection *> *next) {
    if (!previous || previous.count!=next.count) return NO;
    for (NSUInteger i=0;i<previous.count;i++) {
        NMSettingsSection *a=previous[i], *b=next[i];
        if (a==b) continue;
        if (![a.identifier isEqual:b.identifier] || ![a.items isEqualToArray:b.items]) return NO;
    }
    return YES;
}

@implementation NMSettingsDataSource

- (instancetype)init {
    return [self initWithFeatureCategory:NMFeatureCategoryExperience];
}

- (instancetype)initWithFeatureCategory:(NMFeatureCategory)category {
    return [self initWithCategory:category global:NO];
}

+ (instancetype)globalSearchDataSource {
    return [[self alloc] initWithCategory:NMFeatureCategoryExperience global:YES];
}

- (instancetype)initWithCategory:(NMFeatureCategory)category global:(BOOL)global {
    self=[super init];
    if (self) {
        _selectedCategory=category;
        _globalScope=global;
        [self reload];
    }
    return self;
}

- (void)reload {
    NSMutableDictionary<NSNumber *,NSMutableArray<NMSettingsItem *> *> *groups=[NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        if (!self.globalScope && feature.category!=self.selectedCategory) continue;
        NSNumber *key=@(feature.category);
        if (!groups[key]) groups[key]=[NSMutableArray array];
        [groups[key] addObject:[NMSettingsItem featureItem:feature]];
    }
    NSMutableArray<NMSettingsSection *> *sections=[NSMutableArray array];
    for (NSNumber *key in @[@(NMFeatureCategoryExperience),@(NMFeatureCategoryInterface),@(NMFeatureCategoryDiagnostics)]) {
        NMFeatureCategory category=(NMFeatureCategory)key.unsignedIntegerValue;
        if (!self.globalScope && category!=self.selectedCategory) continue;
        NSArray *items=groups[key];
        if (category==NMFeatureCategoryInterface && items.count) {
            NMSettingsItem *preview=[NMSettingsItem actionItem:NMSettingsItemKindVisualPreview
                title:@"60 秒视觉预览" detail:@"逐项试用、核对和分享验收记录，不改动开关"];
            items=[@[preview] arrayByAddingObjectsFromArray:items];
        }
        if (items.count) {
            [sections addObject:[[NMSettingsSection alloc] initWithIdentifier:NMCategorySectionIdentifier(category)
                title:NMFeatureCategoryTitle(category)
                footer:@"功能按宿主能力启用；不会修改会员、支付、账号或内容权限。" items:items]];
        }
        if (category==NMFeatureCategoryExperience) [sections addObject:NMStatisticsSection()];
        if (category==NMFeatureCategoryDiagnostics) [sections addObject:NMEngineeringSection()];
    }
    [sections addObject:NMAboutSection()];
    self.allSections=sections;
    self.sections=nil;
    self.appliedTerms=nil;
    [self updateQuery:self.query ?: @"" featureFilter:self.featureFilter];
}

- (void)applyFeatureCategory:(NMFeatureCategory)category {
    if (!self.globalScope && category==self.selectedCategory) {
        [self updateQuery:self.query featureFilter:self.featureFilter];
        return;
    }
    self.globalScope=NO;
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
    [self updateQuery:self.query featureFilter:filter];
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
    [self updateQuery:query featureFilter:self.featureFilter];
}

- (BOOL)updateQuery:(NSString *)query featureFilter:(NMSettingsFeatureFilter)filter {
    self.query=query ?: @"";
    if (filter>NMSettingsFeatureFilterReady) filter=NMSettingsFeatureFilterAll;
    NSArray<NSString *> *terms=NMSettingsSearchTerms(self.query);
    BOOL live=(filter==NMSettingsFeatureFilterEnabled || filter==NMSettingsFeatureFilterDisabled);
    if (!live && filter==self.featureFilter && [self.appliedTerms isEqualToArray:terms]) return NO;
    self.appliedTerms=terms;
    self.featureFilter=filter;

    NSArray<NMSettingsSection *> *next=self.allSections;
    if (terms.count || filter!=NMSettingsFeatureFilterAll) {
        NSMutableArray *matches=[NSMutableArray array];
        for (NMSettingsSection *section in self.allSections) {
            NSMutableArray *rows=[NSMutableArray array];
            for (NMSettingsItem *item in section.items) {
                if (![self itemMatchesFeatureFilter:item]) continue;
                if (terms.count && !NMSettingsSearchMatches(terms,
                    @[section.title,item.title,item.detail,item.feature.identifier ?: @""])) continue;
                [rows addObject:item];
            }
            if (!rows.count) continue;
            if (rows.count==section.items.count) [matches addObject:section];
            else [matches addObject:[[NMSettingsSection alloc] initWithIdentifier:section.identifier
                title:section.title footer:section.footer items:rows]];
        }
        next=matches;
    }
    if (NMSameRows(self.sections,next)) return NO;
    self.sections=next;
    return YES;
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
