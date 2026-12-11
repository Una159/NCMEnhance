#import "NMSettingsModelResolver.h"
#import "NMRuntimeIntrospection.h"

@interface NMSettingsModelCandidate ()
@property(nonatomic,copy,readwrite) NSString *requestedName;
@property(nonatomic,copy,readwrite) NSString *resolvedName;
@property(nonatomic,assign,readwrite) NMSettingsModelRole role;
@property(nonatomic,assign,readwrite) BOOL available;
@property(nonatomic,assign,readwrite) BOOL swiftRuntimeClass;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *properties;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *ivars;
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *methods;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *semanticFields;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@end

@implementation NMSettingsModelCandidate
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"requestedName": self.requestedName ?: @"",
        @"resolvedName": self.resolvedName ?: @"",
        @"role": NMSettingsModelRoleTitle(self.role),
        @"available": @(self.available),
        @"swiftRuntimeClass": @(self.swiftRuntimeClass),
        @"properties": self.properties ?: @[],
        @"ivars": self.ivars ?: @[],
        @"methods": self.methods ?: @[],
        @"semanticFields": self.semanticFields ?: @[],
        @"blockers": self.blockers ?: @[]
    };
}
@end

@interface NMSettingsModelResolution ()
@property(nonatomic,copy,readwrite) NSArray<NMSettingsModelCandidate *> *candidates;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *availableClasses;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@property(nonatomic,assign,readwrite) BOOL mayObserve;
@property(nonatomic,assign,readwrite) BOOL mayConstruct;
@end

@implementation NMSettingsModelResolution
- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *items=[NSMutableArray array];
    for(NMSettingsModelCandidate *candidate in self.candidates) {
        [items addObject:[candidate dictionaryRepresentation]];
    }
    return @{
        @"candidates": items,
        @"availableClasses": self.availableClasses ?: @[],
        @"blockers": self.blockers ?: @[],
        @"mayObserve": @(self.mayObserve),
        @"mayConstruct": @(self.mayConstruct)
    };
}
@end

NSArray<NSString *> *NMSettingsKnownModelClassNames(void) {
    return @[
        @"SettingArrowCellModel",
        @"SettingArrowCellModelStruct",
        @"SettingSwitchCellModel",
        @"SettingSwitchCellModelStruct",
        @"SettingCellModel",
        @"SettingSectionHeaderFooterModel",
        @"SettingTimerCellModel",
        @"SettingTimerCellModelStruct",
        @"SettingInoperableCellModel",
        @"SettingInoperableCellModelStruct"
    ];
}

static NMSettingsModelRole NMRoleForName(NSString *name) {
    NSString *lower=name.lowercaseString;
    if([lower containsString:@"arrow"]) return NMSettingsModelRoleArrow;
    if([lower containsString:@"switch"]) return NMSettingsModelRoleSwitch;
    if([lower containsString:@"section"]) return NMSettingsModelRoleSectionHeaderFooter;
    if([lower containsString:@"timer"]) return NMSettingsModelRoleTimer;
    if([lower containsString:@"inoperable"]) return NMSettingsModelRoleInoperable;
    if([lower containsString:@"cellmodel"]) return NMSettingsModelRoleGenericCell;
    return NMSettingsModelRoleUnknown;
}

static BOOL NMLooksSwiftRuntimeName(NSString *name) {
    return [name hasPrefix:@"_Tt"] || [name containsString:@"."];
}

static BOOL NMSemanticToken(NSString *value) {
    NSString *lower=value.lowercaseString;
    NSArray *tokens=@[@"title",@"text",@"detail",@"action",@"handler",@"deeplink",@"url",
                      @"icon",@"image",@"type",@"identifier",@"section",@"cell",@"switch",
                      @"enable",@"select",@"click",@"tap"];
    for(NSString *token in tokens) if([lower containsString:token]) return YES;
    return NO;
}

static NSArray<NSString *> *NMSemanticFields(NMRuntimeClassInfo *info) {
    NSMutableOrderedSet *fields=[NSMutableOrderedSet orderedSet];
    for(NSString *value in info.properties) if(NMSemanticToken(value)) [fields addObject:value];
    for(NSString *value in info.ivars) if(NMSemanticToken(value)) [fields addObject:value];
    for(NMRuntimeMethodInfo *method in info.instanceMethods) {
        if(NMSemanticToken(method.selectorName)) [fields addObject:method.selectorName];
    }
    return fields.array;
}

static NSArray<NSDictionary *> *NMRelevantMethods(NMRuntimeClassInfo *info) {
    NSMutableArray *methods=[NSMutableArray array];
    for(NMRuntimeMethodInfo *method in info.instanceMethods) {
        NSString *selector=method.selectorName ?: @"";
        if([selector hasPrefix:@"init"] || NMSemanticToken(selector)) {
            [methods addObject:@{
                @"selector": selector,
                @"typeEncoding": method.typeEncoding ?: @"",
                @"classMethod": @(method.classMethod)
            }];
        }
        if(methods.count>=80) break;
    }
    return methods;
}

static NMSettingsModelCandidate *NMInspectModel(NSString *name) {
    NMSettingsModelCandidate *candidate=[NMSettingsModelCandidate new];
    candidate.requestedName=name ?: @"";
    candidate.role=NMRoleForName(name);
    Class cls=NSClassFromString(name);
    candidate.available=cls!=Nil;
    candidate.resolvedName=cls ? NSStringFromClass(cls) : @"";
    candidate.swiftRuntimeClass=NMLooksSwiftRuntimeName(candidate.resolvedName);
    if(!cls) {
        candidate.properties=@[];
        candidate.ivars=@[];
        candidate.methods=@[];
        candidate.semanticFields=@[];
        candidate.blockers=@[@"runtime model class unavailable"];
        return candidate;
    }

    NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:candidate.resolvedName];
    candidate.properties=info.properties ?: @[];
    candidate.ivars=info.ivars ?: @[];
    candidate.methods=NMRelevantMethods(info);
    candidate.semanticFields=NMSemanticFields(info);

    NSMutableArray *blockers=[NSMutableArray array];
    if(candidate.swiftRuntimeClass)
        [blockers addObject:@"Swift runtime model must not be constructed without verified ownership semantics"];
    if(!candidate.semanticFields.count)
        [blockers addObject:@"no title/action/identifier semantic field observed"];
    [blockers addObject:@"model initializer and section ownership remain device-verified requirements"];
    candidate.blockers=blockers;
    return candidate;
}

NMSettingsModelResolution *NMResolveSettingsModels(void) {
    NMSettingsModelResolution *resolution=[NMSettingsModelResolution new];
    NSMutableArray *candidates=[NSMutableArray array];
    NSMutableArray *available=[NSMutableArray array];
    for(NSString *name in NMSettingsKnownModelClassNames()) {
        NMSettingsModelCandidate *candidate=NMInspectModel(name);
        [candidates addObject:candidate];
        if(candidate.available) [available addObject:candidate.resolvedName];
    }
    resolution.candidates=candidates;
    resolution.availableClasses=available;
    resolution.mayObserve=available.count>0;
    resolution.mayConstruct=NO;
    NSMutableArray *blockers=[NSMutableArray array];
    if(!available.count) [blockers addObject:@"no known NetEase settings model class resolved at runtime"];
    [blockers addObject:@"native model construction remains disabled until initializer ABI and ownership are verified"];
    resolution.blockers=blockers;
    return resolution;
}

NSDictionary *NMSettingsModelResolutionSnapshot(void) {
    return [[NMResolveSettingsModels() dictionaryRepresentation] copy];
}

NSString *NMSettingsModelRoleTitle(NMSettingsModelRole role) {
    switch(role) {
        case NMSettingsModelRoleArrow: return @"arrow";
        case NMSettingsModelRoleSwitch: return @"switch";
        case NMSettingsModelRoleGenericCell: return @"generic-cell";
        case NMSettingsModelRoleSectionHeaderFooter: return @"section-header-footer";
        case NMSettingsModelRoleTimer: return @"timer";
        case NMSettingsModelRoleInoperable: return @"inoperable";
        case NMSettingsModelRoleUnknown: return @"unknown";
    }
    return @"unknown";
}
