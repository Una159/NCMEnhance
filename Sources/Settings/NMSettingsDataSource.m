#import "NMSettingsDataSource.h"
#import "../Core/NMSettingsSearch.h"
#import "../Core/NMVisualPolicy.h"
#import "../Core/NMStrongGlassPolicy.h"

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
@property(nonatomic,assign) BOOL proScope;
@property(nonatomic,assign) NMSettingsHomeAction panelAction;
- (instancetype)initWithCategory:(NMFeatureCategory)category global:(BOOL)global;
@end

// Keep navigation metadata independent from persisted switches. Both
// categories can open verification, but the global index owns only one row.
static NMSettingsItem *NMVerificationAction(void) {
    static NMSettingsItem *item;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        item=[NMSettingsItem actionItem:NMSettingsItemKindInterfaceVerification
            title:@"主界面组件验证" detail:@"核对观察到的组件，确认或撤销授权"];
    });
    return item;
}

static NMSettingsSection *NMGroup(NSString *identifier, NSString *title, NSArray<NMSettingsItem *> *items) {
    return [[NMSettingsSection alloc] initWithIdentifier:identifier title:title footer:@"" items:items];
}

static NSArray<NMSettingsSection *> *NMEngineeringSections(BOOL includeVerification) {
    static NSArray *local, *global;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NMSettingsSection *health=NMGroup(@"engineering",@"运行与自检",@[
            [NMSettingsItem actionItem:NMSettingsItemKindDiagnostics title:@"运行状态" detail:@"页面耗时、刷新次数与各项功能状态"],
            [NMSettingsItem actionItem:NMSettingsItemKindSelfCheck title:@"工程自检" detail:@"检查运行环境、功能注册和组件支持情况"],
            [NMSettingsItem actionItem:NMSettingsItemKindEventLog title:@"事件记录" detail:@"查看本次运行中的插件事件"],
            [NMSettingsItem actionItem:NMSettingsItemKindLifecycle title:@"宿主生命周期" detail:@"查看设置页的进出和层级变化"]
        ]);
        NSArray *components=@[
            [NMSettingsItem actionItem:NMSettingsItemKindSettingsProbe title:@"设置宿主探测" detail:@"查看网易云设置页的可见行和视图层级"],
            [NMSettingsItem actionItem:NMSettingsItemKindContractVerification title:@"原生入口验证" detail:@"检查设置入口是否具备插入条件"],
            [NMSettingsItem actionItem:NMSettingsItemKindRuntimeInspector title:@"Runtime 能力" detail:@"检查设置控制器、Cell 和 Frame"],
            [NMSettingsItem actionItem:NMSettingsItemKindBridgeEvidence title:@"原生组件证据" detail:@"Bridge Evidence · Model、Selector 与 ABI 验证结果"]
        ];
        NMSettingsSection *exports=NMGroup(@"engineering.reports",@"诊断报告",@[
            [NMSettingsItem actionItem:NMSettingsItemKindExportReport title:@"导出完整诊断"
                detail:@"一次分享：运行摘要、诊断 JSON、原生入口验证、组件证据、事件和日志"]
        ]);
        NMSettingsSection *configuration=NMGroup(@"engineering.configuration",@"配置管理",@[
            [NMSettingsItem actionItem:NMSettingsItemKindExportConfiguration title:@"导出插件配置" detail:@"仅备份功能开关，不含账号与诊断日志"],
            [NMSettingsItem actionItem:NMSettingsItemKindImportConfiguration title:@"导入插件配置" detail:@"从备份预览并恢复开关"],
            [NMSettingsItem actionItem:NMSettingsItemKindResetConfiguration title:@"恢复默认开关" detail:@"将开关恢复为初始状态"],
            [NMSettingsItem actionItem:NMSettingsItemKindUndoConfiguration title:@"撤销上次配置更改" detail:@"还原本次运行中最近一次批量更改"]
        ]);
        NSArray *withVerification=[@[NMVerificationAction()] arrayByAddingObjectsFromArray:components];
        local=@[health,NMGroup(@"engineering.components",@"组件与入口",withVerification),exports,configuration];
        global=@[health,NMGroup(@"engineering.components",@"组件与入口",components),exports,configuration];
    });
    return includeVerification ? local : global;
}

// The registry still determines feature identity, availability, order within
// each group and defaults. A newly registered visual setting stays visible
// even before it receives an explicit placement.
static NSArray<NMSettingsSection *> *NMInterfaceSections(NSArray<NMSettingsItem *> *items) {
    NMSettingsItem *preview=[NMSettingsItem actionItem:NMSettingsItemKindVisualPreview
        title:@"60 秒视觉预览" detail:@"逐项试用并分享验收记录，不改动开关"];
    NSMutableArray *tools=[NSMutableArray arrayWithObjects:preview,NMVerificationAction(),nil];
    NSMutableArray *tab=[NSMutableArray array], *bar=[NSMutableArray array];
    NSMutableArray *appearance=[NSMutableArray array], *observation=[NSMutableArray array], *strong=[NSMutableArray array];
    BOOL hasHomeGlass=NO;
    for (NMSettingsItem *item in items) {
        NSString *key=item.feature.identifier;
        if ([key isEqual:NMTabGlassID]) hasHomeGlass=YES;
        if ([key isEqual:@"interface.runtime_observer"]) [tools addObject:item];
        else if ([key isEqual:NMTabGlassID] || [key isEqual:NMTabShadowID]) [tab addObject:item];
        else if ([key isEqual:NMPlaybarGlassID] || [key isEqual:NMPlaybarShadowID]) [bar addObject:item];
        else if ([key isEqual:@"interface.navigation_diagnostics"] ||
                 [key isEqual:@"interface.playback_diagnostics"]) [observation addObject:item];
        else if (NMIsStrongGlassFeature(key)) [strong addObject:item];
        else [appearance addObject:item];
    }
    if (hasHomeGlass) [appearance insertObject:[NMSettingsItem actionItem:NMSettingsItemKindHomeBarStyle
        title:@"底栏与播放条" detail:@"分别设置材质和渲染方式，调整底栏外观、边距和弧度"] atIndex:0];
    NSMutableArray *sections=[NSMutableArray arrayWithObject:NMGroup(@"interface",@"预览与验证",tools)];
    if (tab.count) [sections addObject:NMGroup(@"interface.tab",@"底栏",tab)];
    if (bar.count) [sections addObject:NMGroup(@"interface.playbar",@"迷你播放条",bar)];
    if (appearance.count) [sections addObject:NMGroup(@"interface.appearance",@"外观",appearance)];
    if (observation.count) [sections addObject:NMGroup(@"interface.observation",@"界面诊断",observation)];
    if (strong.count) [sections addObject:NMGroup(@"interface.strong",@"全量强兼",strong)];
    return [sections copy];
}

static NSString *NMSearchScope(NMSettingsSection *section) {
    // Older queries used the category title when it was the only header.
    if ([section.identifier hasPrefix:@"interface"]) return @"界面 界面功能";
    if ([section.identifier hasPrefix:@"engineering"]) return @"工程诊断 运行诊断";
    if ([section.identifier hasPrefix:@"experience"]) return @"体验功能";
    return @"";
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
            footer:@"" items:@[about]];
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

// Focused developer panel: only the existing advertising settings, tab
// visual settings and useful diagnostics are exposed. Retired feature
// identifiers remain registered for configuration compatibility.
static NMSettingsHomeAction NMProPanelForItem(NMSettingsItem *item) {
    if (item.kind==NMSettingsItemKindFeature) {
        NSString *key=item.feature.identifier;
        if ([@[@"experience.launch_ad",@"experience.internal_ads",@"experience.popup_suppression"] containsObject:key] ||
            [key hasPrefix:@"experience.ad_surface."])
            return NMSettingsHomeActionExperience;
        if ([key isEqual:NMTabGlassID] || [key isEqual:NMTabShadowID])
            return NMSettingsHomeActionInterface;
        if ([key isEqual:@"interface.strong.player"]) return NMSettingsHomeActionPlayback;
        if ([@[@"interface.runtime_observer",@"interface.navigation_diagnostics",@"interface.strong.strategy"] containsObject:key])
            return NMSettingsHomeActionDiagnostics;
        return NMSettingsHomeActionPersonalization; // hidden, not a home or search destination
    }
    switch (item.kind) {
        case NMSettingsItemKindHomeBarStyle:
        case NMSettingsItemKindVisualPreview: return NMSettingsHomeActionInterface;
        case NMSettingsItemKindExperienceStatistics: return NMSettingsHomeActionExperience;
        case NMSettingsItemKindPanelTheme: return NMSettingsHomeActionPersonalization;
        case NMSettingsItemKindAbout: return NMSettingsHomeActionAbout;
        default: return NMSettingsHomeActionDiagnostics;
    }
}

NSArray<NMFeatureDescriptor *> *NMSettingsFocusedFeatures(void) {
    NSMutableArray<NMFeatureDescriptor *> *features=[NSMutableArray array];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        NMSettingsHomeAction panel=NMProPanelForItem([NMSettingsItem featureItem:feature]);
        if (panel==NMSettingsHomeActionExperience || panel==NMSettingsHomeActionInterface ||
            panel==NMSettingsHomeActionPlayback || panel==NMSettingsHomeActionDiagnostics)
            [features addObject:feature];
    }
    return [features copy];
}

static NSArray<NMSettingsSection *> *NMProProject(NSArray<NMSettingsSection *> *sections, NMSettingsHomeAction action) {
    NSMutableArray *result=[NSMutableArray array];
    NSMutableArray *advancedTools=[NSMutableArray array];
    for (NMSettingsSection *section in sections) {
        NSMutableArray *rows=[NSMutableArray array];
        for (NMSettingsItem *item in section.items) {
            NMSettingsHomeAction owner=NMProPanelForItem(item);
            if (owner==NMSettingsHomeActionAbout || owner==NMSettingsHomeActionPersonalization) continue;
            if (action==NMSettingsHomeActionAll || owner==action ||
                (action==NMSettingsHomeActionInterface && item.kind==NMSettingsItemKindInterfaceVerification))
                [rows addObject:item];
        }
        if (!rows.count) continue;
        NSString *title=section.title;
        if ([section.identifier isEqual:@"experience"]) title=@"去广告";
        if (action==NMSettingsHomeActionPlayback) title=@"播放页控制区";
        if (action==NMSettingsHomeActionDiagnostics && [section.identifier isEqual:@"interface"])
            title=@"组件验证与观察";
        if ([section.identifier isEqual:@"interface.appearance"] &&
            [rows count]==1 && ((NMSettingsItem *)rows.firstObject).kind==NMSettingsItemKindHomeBarStyle) {
            rows=[NSMutableArray arrayWithObject:[NMSettingsItem actionItem:NMSettingsItemKindHomeBarStyle
                title:@"底栏外观参数" detail:@"材质、边距、弧度与渲染选择"]];
            title=@"底栏参数";
        }
        NMSettingsSection *group=[[NMSettingsSection alloc] initWithIdentifier:section.identifier
            title:title footer:section.footer items:rows];
        // Debug/verification and reports are easy to find at the top of
        // Advanced; experimental visual and promotion switches stay below.
        if (action==NMSettingsHomeActionDiagnostics &&
            ([section.identifier isEqual:@"interface"] || [section.identifier hasPrefix:@"engineering"]))
            [advancedTools addObject:group];
        else [result addObject:group];
    }
    if (advancedTools.count) return [advancedTools arrayByAddingObjectsFromArray:result];
    return result;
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

- (instancetype)initWithPanelAction:(NMSettingsHomeAction)action {
    self=[super init];
    if (self) {
        _globalScope=YES;
        _proScope=YES;
        _panelAction=action;
        [self reload];
    }
    return self;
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
        if (category==NMFeatureCategoryInterface) {
            if (items.count) [sections addObjectsFromArray:NMInterfaceSections(items)];
            continue;
        }
        if (category==NMFeatureCategoryExperience && items.count) {
            NSMutableArray *general=[NSMutableArray array], *ads=[NSMutableArray array];
            for (NMSettingsItem *item in items) {
                if ([item.feature.identifier hasPrefix:@"experience.ad_surface."]) [ads addObject:item];
                else [general addObject:item];
            }
            if (general.count) [sections addObject:NMGroup(@"experience",@"体验优化",general)];
            if (ads.count) [sections addObject:NMGroup(@"experience.ad_surface",@"分项广告与推广",ads)];
        } else if (items.count) {
            [sections addObject:NMGroup(NMCategorySectionIdentifier(category),NMFeatureCategoryTitle(category),items)];
        }
        if (category==NMFeatureCategoryExperience) [sections addObject:NMStatisticsSection()];
        if (category==NMFeatureCategoryDiagnostics) {
            BOOL indexedInInterface=self.globalScope && groups[@(NMFeatureCategoryInterface)].count>0;
            [sections addObjectsFromArray:NMEngineeringSections(!indexedInInterface)];
        }
    }
    [sections addObject:NMAboutSection()];
    self.allSections=self.proScope ? NMProProject(sections,self.panelAction) : sections;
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
    self.proScope=NO;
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
            NSString *scope=terms.count ? NMSearchScope(section) : @"";
            NSMutableArray *rows=[NSMutableArray array];
            for (NMSettingsItem *item in section.items) {
                if (![self itemMatchesFeatureFilter:item]) continue;
                if (terms.count && !NMSettingsSearchMatches(terms,
                    @[section.title,scope,item.title,item.detail,item.feature.identifier ?: @""])) continue;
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
