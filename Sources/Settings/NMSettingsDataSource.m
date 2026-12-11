#import "NMSettingsDataSource.h"

@interface NMSettingsItem ()
@property(nonatomic,assign,readwrite) NMSettingsItemKind kind;
@property(nonatomic,copy,readwrite) NSString *title;
@property(nonatomic,copy,readwrite) NSString *detail;
@property(nonatomic,strong,readwrite) NMFeatureDescriptor *feature;
@end

@implementation NMSettingsItem
+ (instancetype)featureItem:(NMFeatureDescriptor *)feature {
    NMSettingsItem *item = [NMSettingsItem new];
    item.kind = NMSettingsItemKindFeature;
    item.title = feature.title;
    item.detail = feature.featureDescription;
    item.feature = feature;
    return item;
}
+ (instancetype)actionItem:(NMSettingsItemKind)kind title:(NSString *)title detail:(NSString *)detail {
    NMSettingsItem *item = [NMSettingsItem new];
    item.kind = kind;
    item.title = title;
    item.detail = detail;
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
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            footer:(NSString *)footer
                             items:(NSArray<NMSettingsItem *> *)items {
    self = [super init];
    if (!self) return nil;
    _identifier = [identifier copy];
    _title = [title copy];
    _footer = [footer copy];
    _items = [items copy] ?: @[];
    return self;
}
@end

@interface NMSettingsDataSource ()
@property(nonatomic,copy,readwrite) NSArray<NMSettingsSection *> *sections;
@property(nonatomic,copy,readwrite) NSString *query;
@property(nonatomic,copy) NSArray<NMSettingsSection *> *allSections;
@end

@implementation NMSettingsDataSource

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    [self reload];
    return self;
}

- (void)reload {
    NSMutableArray *featureItems = [NSMutableArray array];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        [featureItems addObject:[NMSettingsItem featureItem:feature]];
    }

    NMSettingsSection *experience = [[NMSettingsSection alloc]
        initWithIdentifier:@"experience"
        title:@"体验优化"
        footer:@"仅启用经过明确边界控制的功能。不会修改会员、支付、账号或内容权限。"
        items:featureItems];

    NMSettingsSection *diagnostics = [[NMSettingsSection alloc]
        initWithIdentifier:@"diagnostics"
        title:@"工程诊断"
        footer:@"诊断信息用于确认网易云版本、运行时类与插件功能状态。"
        items:@[
            [NMSettingsItem actionItem:NMSettingsItemKindDiagnostics
                                 title:@"运行状态"
                                detail:@"查看宿主版本、设备环境、运行时类和功能状态"],
            [NMSettingsItem actionItem:NMSettingsItemKindExportJSON
                                 title:@"导出诊断 JSON"
                                detail:@"生成结构化快照，便于版本兼容分析"],
            [NMSettingsItem actionItem:NMSettingsItemKindExportReport
                                 title:@"导出完整报告"
                                detail:@"合并诊断快照和 NCMEnhance 运行日志"],
        ]];

    NMSettingsSection *about = [[NMSettingsSection alloc]
        initWithIdentifier:@"about"
        title:@"关于"
        footer:@"NCMEnhance 专注于网易云音乐客户端体验增强与兼容性工程。"
        items:@[
            [NMSettingsItem actionItem:NMSettingsItemKindAbout
                                 title:@"NCMEnhance"
                                detail:@"运行时增强插件"]
        ]];

    self.allSections = @[experience, diagnostics, about];
    [self applySearchQuery:self.query ?: @""];
}

- (void)applySearchQuery:(NSString *)query {
    self.query = [query copy] ?: @"";
    NSString *needle = [self.query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (needle.length == 0) {
        self.sections = self.allSections;
        return;
    }

    NSMutableArray *result = [NSMutableArray array];
    for (NMSettingsSection *section in self.allSections) {
        NSMutableArray *items = [NSMutableArray array];
        for (NMSettingsItem *item in section.items) {
            BOOL titleMatch = [item.title rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
            BOOL detailMatch = [item.detail rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
            BOOL identifierMatch = item.feature &&
                [item.feature.identifier rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
            if (titleMatch || detailMatch || identifierMatch) [items addObject:item];
        }
        if (items.count > 0) {
            [result addObject:[[NMSettingsSection alloc]
                initWithIdentifier:section.identifier
                title:section.title
                footer:section.footer
                items:items]];
        }
    }
    self.sections = result;
}

- (NMSettingsSection *)sectionAtIndex:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)self.sections.count) return nil;
    return self.sections[(NSUInteger)section];
}

- (NMSettingsItem *)itemAtIndexPath:(NSIndexPath *)indexPath {
    NMSettingsSection *section = [self sectionAtIndex:indexPath.section];
    if (!section || indexPath.row < 0 || indexPath.row >= (NSInteger)section.items.count) return nil;
    return section.items[(NSUInteger)indexPath.row];
}
@end
