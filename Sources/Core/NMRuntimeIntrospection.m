#import "NMRuntimeIntrospection.h"

@interface NMRuntimeMethodInfo ()
@property(nonatomic,copy,readwrite) NSString *selectorName;
@property(nonatomic,copy,readwrite) NSString *typeEncoding;
@property(nonatomic,assign,readwrite) BOOL classMethod;
@end

@implementation NMRuntimeMethodInfo
- (instancetype)initWithSelectorName:(NSString *)selectorName
                        typeEncoding:(NSString *)typeEncoding
                         classMethod:(BOOL)classMethod {
    self = [super init];
    if (!self) return nil;
    _selectorName = [selectorName copy] ?: @"";
    _typeEncoding = [typeEncoding copy] ?: @"";
    _classMethod = classMethod;
    return self;
}
@end

@interface NMRuntimeClassInfo ()
@property(nonatomic,copy,readwrite) NSString *requestedName;
@property(nonatomic,copy,readwrite) NSString *resolvedName;
@property(nonatomic,assign,readwrite) BOOL available;
@property(nonatomic,copy,readwrite) NSArray<NMRuntimeMethodInfo *> *instanceMethods;
@property(nonatomic,copy,readwrite) NSArray<NMRuntimeMethodInfo *> *classMethods;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *properties;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *ivars;
@end

@implementation NMRuntimeClassInfo

+ (NSArray<NMRuntimeMethodInfo *> *)methodsForClass:(Class)cls classMethods:(BOOL)classMethods {
    if (!cls) return @[];
    Class target = classMethods ? object_getClass(cls) : cls;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(target, &count);
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int index = 0; index < count; index++) {
        Method method = methods[index];
        SEL selector = method_getName(method);
        const char *types = method_getTypeEncoding(method);
        NSString *selectorName = selector ? NSStringFromSelector(selector) : @"";
        NSString *typeEncoding = types ? [NSString stringWithUTF8String:types] : @"";
        [result addObject:[[NMRuntimeMethodInfo alloc] initWithSelectorName:selectorName
                                                              typeEncoding:typeEncoding
                                                               classMethod:classMethods]];
    }
    free(methods);
    [result sortUsingComparator:^NSComparisonResult(NMRuntimeMethodInfo *left, NMRuntimeMethodInfo *right) {
        return [left.selectorName compare:right.selectorName];
    }];
    return result;
}

+ (NSArray<NSString *> *)propertiesForClass:(Class)cls {
    if (!cls) return @[];
    unsigned int count = 0;
    objc_property_t *properties = class_copyPropertyList(cls, &count);
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int index = 0; index < count; index++) {
        const char *name = property_getName(properties[index]);
        if (name) [result addObject:[NSString stringWithUTF8String:name]];
    }
    free(properties);
    [result sortUsingSelector:@selector(compare:)];
    return result;
}

+ (NSArray<NSString *> *)ivarsForClass:(Class)cls {
    if (!cls) return @[];
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(cls, &count);
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int index = 0; index < count; index++) {
        const char *name = ivar_getName(ivars[index]);
        const char *type = ivar_getTypeEncoding(ivars[index]);
        if (!name) continue;
        NSString *ivarName = [NSString stringWithUTF8String:name];
        NSString *ivarType = type ? [NSString stringWithUTF8String:type] : @"";
        [result addObject:[NSString stringWithFormat:@"%@:%@", ivarName, ivarType]];
    }
    free(ivars);
    [result sortUsingSelector:@selector(compare:)];
    return result;
}

+ (instancetype)inspectClassNamed:(NSString *)name {
    NMRuntimeClassInfo *info = [NMRuntimeClassInfo new];
    info.requestedName = name ?: @"";
    Class cls = name.length ? NSClassFromString(name) : Nil;
    info.available = cls != Nil;
    info.resolvedName = cls ? NSStringFromClass(cls) : @"";
    info.instanceMethods = [self methodsForClass:cls classMethods:NO];
    info.classMethods = [self methodsForClass:cls classMethods:YES];
    info.properties = [self propertiesForClass:cls];
    info.ivars = [self ivarsForClass:cls];
    return info;
}

- (BOOL)hasInstanceSelector:(SEL)selector {
    NSString *needle = NSStringFromSelector(selector);
    for (NMRuntimeMethodInfo *method in self.instanceMethods) {
        if ([method.selectorName isEqualToString:needle]) return YES;
    }
    return NO;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *instanceMethods = [NSMutableArray array];
    for (NMRuntimeMethodInfo *method in self.instanceMethods) {
        [instanceMethods addObject:@{
            @"selector": method.selectorName ?: @"",
            @"types": method.typeEncoding ?: @""
        }];
    }
    NSMutableArray *classMethods = [NSMutableArray array];
    for (NMRuntimeMethodInfo *method in self.classMethods) {
        [classMethods addObject:@{
            @"selector": method.selectorName ?: @"",
            @"types": method.typeEncoding ?: @""
        }];
    }
    return @{
        @"requestedName": self.requestedName ?: @"",
        @"resolvedName": self.resolvedName ?: @"",
        @"available": @(self.available),
        @"instanceMethods": instanceMethods,
        @"classMethods": classMethods,
        @"properties": self.properties ?: @[],
        @"ivars": self.ivars ?: @[]
    };
}
@end

Class NMRuntimeResolveFirstClass(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        Class cls = NSClassFromString(name);
        if (cls) return cls;
    }
    return Nil;
}

NSArray<NSString *> *NMRuntimeClassCandidatesForSettings(void) {
    return @[
        @"BNUser.SettingViewController",
        @"_TtC6BNUser21SettingViewController",
        @"SettingViewController",
        @"NMSettingTabViewController"
    ];
}

NSArray<NSString *> *NMRuntimeClassCandidatesForSettingsCell(void) {
    return @[
        @"BNUser.SettingArrowCell",
        @"_TtC6BNUser16SettingArrowCell",
        @"SettingArrowCell"
    ];
}

NSArray<NSString *> *NMRuntimeClassCandidatesForSettingsFrame(void) {
    return @[
        @"BNUser.BNSettingFrameView",
        @"_TtC6BNUser18BNSettingFrameView",
        @"BNUser.SettingFrameView",
        @"_TtC6BNUser16SettingFrameView",
        @"SettingFrameView"
    ];
}

static NSDictionary *NMRuntimeCandidateSnapshot(NSArray<NSString *> *candidates) {
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *name in candidates) {
        NMRuntimeClassInfo *info = [NMRuntimeClassInfo inspectClassNamed:name];
        [items addObject:[info dictionaryRepresentation]];
    }
    Class resolved = NMRuntimeResolveFirstClass(candidates);
    return @{
        @"resolved": resolved ? NSStringFromClass(resolved) : @"",
        @"candidates": items
    };
}

NSDictionary *NMRuntimeSettingsCapabilitySnapshot(void) {
    return @{
        @"controller": NMRuntimeCandidateSnapshot(NMRuntimeClassCandidatesForSettings()),
        @"arrowCell": NMRuntimeCandidateSnapshot(NMRuntimeClassCandidatesForSettingsCell()),
        @"frameView": NMRuntimeCandidateSnapshot(NMRuntimeClassCandidatesForSettingsFrame())
    };
}
