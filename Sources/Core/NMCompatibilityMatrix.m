#import "NMCompatibilityMatrix.h"
#import "NMRuntimeIntrospection.h"

@implementation NMCapability
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            detail:(NSString *)detail
                             state:(NMCapabilityState)state
                    runtimeClasses:(NSArray<NSString *> *)runtimeClasses
                         selectors:(NSArray<NSString *> *)selectors {
    self = [super init];
    if (!self) return nil;
    _identifier = [identifier copy] ?: @"";
    _title = [title copy] ?: @"";
    _detail = [detail copy] ?: @"";
    _state = state;
    _runtimeClasses = [runtimeClasses copy] ?: @[];
    _selectors = [selectors copy] ?: @[];
    return self;
}
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"identifier": self.identifier,
        @"title": self.title,
        @"detail": self.detail,
        @"state": @(self.state),
        @"stateTitle": NMCapabilityStateTitle(self.state),
        @"runtimeClasses": self.runtimeClasses,
        @"selectors": self.selectors
    };
}
@end

static BOOL NMAnyClassAvailable(NSArray<NSString *> *names) {
    return NMRuntimeResolveFirstClass(names) != Nil;
}

static NMCapabilityState NMStateForClasses(NSArray<NSString *> *classes, BOOL verified) {
    if (!NMAnyClassAvailable(classes)) return NMCapabilityStateUnavailable;
    return verified ? NMCapabilityStateVerified : NMCapabilityStateObserved;
}

NSArray<NMCapability *> *NMCompatibilityCapabilities(void) {
    NSArray *settingsControllers = NMRuntimeClassCandidatesForSettings();
    NSArray *settingsCells = NMRuntimeClassCandidatesForSettingsCell();
    NSArray *settingsFrames = NMRuntimeClassCandidatesForSettingsFrame();

    return @[
        [[NMCapability alloc] initWithIdentifier:@"launch.skip"
                                          title:@"开屏广告原生跳过"
                                         detail:@"NMLaunchAdSubBaseView / skipAction"
                                          state:NMStateForClasses(@[@"NMLaunchAdSubBaseView"], YES)
                                 runtimeClasses:@[@"NMLaunchAdSubBaseView"]
                                      selectors:@[@"layoutSubviews", @"skipAction", @"topRightSkipBtn", @"delegate"]],
        [[NMCapability alloc] initWithIdentifier:@"settings.host"
                                          title:@"设置宿主"
                                         detail:@"已知设置控制器类（RN 实例入口另行诊断）"
                                          state:NMStateForClasses(settingsControllers, NO)
                                 runtimeClasses:settingsControllers
                                      selectors:@[@"viewDidAppear:"]],
        [[NMCapability alloc] initWithIdentifier:@"settings.arrowCell"
                                          title:@"原生箭头 Cell"
                                         detail:@"旧版原生模型插入能力，不用于 RN 内嵌入口"
                                          state:NMStateForClasses(settingsCells, NO)
                                 runtimeClasses:settingsCells
                                      selectors:@[]],
        [[NMCapability alloc] initWithIdentifier:@"settings.frame"
                                          title:@"设置容器"
                                         detail:@"旧版 BNSettingFrameView / SettingFrameView"
                                          state:NMStateForClasses(settingsFrames, NO)
                                 runtimeClasses:settingsFrames
                                      selectors:@[]],
        [[NMCapability alloc] initWithIdentifier:@"diagnostics.runtime"
                                          title:@"运行时诊断"
                                         detail:@"类、方法、属性和 ivar 能力扫描"
                                          state:NMCapabilityStateVerified
                                 runtimeClasses:@[]
                                      selectors:@[]],
    ];
}

NMCapability *NMCompatibilityCapability(NSString *identifier) {
    for (NMCapability *capability in NMCompatibilityCapabilities()) {
        if ([capability.identifier isEqualToString:identifier]) return capability;
    }
    return nil;
}


NSDictionary *NMCompatibilityGateSnapshot(void) {
    NSArray<NSString *> *required=@[@"launch.skip",@"settings.host",@"settings.arrowCell",@"settings.frame",@"diagnostics.runtime"];
    NSUInteger available=0,verified=0;
    NSMutableArray *missing=[NSMutableArray array],*pending=[NSMutableArray array];
    for(NSString *identifier in required){
        NMCapability *cap=NMCompatibilityCapability(identifier);
        if(!cap || cap.state==NMCapabilityStateUnavailable){[missing addObject:identifier];continue;}
        available++;
        if(cap.state==NMCapabilityStateVerified)verified++; else [pending addObject:identifier];
    }
    NSString *state=missing.count?@"blocked":(verified==required.count?@"verified":@"detected");
    return @{@"state":state,@"scope":@"legacy-native-mutation",@"required":required,@"available":@(available),@"verified":@(verified),@"missing":missing,@"pendingVerification":pending};
}


static NSString *const NMCompatibilityGateBaselineKey=@"NCMEnhance.CompatibilityGateBaseline.v1";

NSDictionary *NMCompatibilityGateTrendSnapshot(void) {
    NSDictionary *current=NMCompatibilityGateSnapshot();
    NSDictionary *previous=[[NSUserDefaults standardUserDefaults] dictionaryForKey:NMCompatibilityGateBaselineKey];
    if(!previous) return @{@"state":@"baseline-missing",@"current":current};
    NSInteger currentAvailable=[current[@"available"] integerValue],previousAvailable=[previous[@"available"] integerValue];
    NSInteger currentVerified=[current[@"verified"] integerValue],previousVerified=[previous[@"verified"] integerValue];
    NSString *trend=@"stable";
    if(currentAvailable<previousAvailable || currentVerified<previousVerified) trend=@"regressed";
    else if(currentAvailable>previousAvailable || currentVerified>previousVerified) trend=@"improved";
    return @{@"state":trend,@"current":current,@"previous":previous};
}

BOOL NMCompatibilityGatePersistCurrentSnapshotIfHealthy(void) {
    NSDictionary *current=NMCompatibilityGateSnapshot();
    if([current[@"state"] isEqualToString:@"blocked"]) return NO;
    NSDictionary *previous=[[NSUserDefaults standardUserDefaults] dictionaryForKey:NMCompatibilityGateBaselineKey];
    if(previous){
        NSInteger currentAvailable=[current[@"available"] integerValue],previousAvailable=[previous[@"available"] integerValue];
        NSInteger currentVerified=[current[@"verified"] integerValue],previousVerified=[previous[@"verified"] integerValue];
        if(currentAvailable<previousAvailable || currentVerified<previousVerified) return NO;
    }
    [[NSUserDefaults standardUserDefaults] setObject:current forKey:NMCompatibilityGateBaselineKey];
    return YES;
}

NSDictionary *NMCompatibilityMatrixSnapshot(void) {
    NSMutableArray *items = [NSMutableArray array];
    NSUInteger verified = 0, observed = 0, unavailable = 0;
    for (NMCapability *capability in NMCompatibilityCapabilities()) {
        [items addObject:[capability dictionaryRepresentation]];
        switch (capability.state) {
            case NMCapabilityStateVerified: verified++; break;
            case NMCapabilityStateObserved: observed++; break;
            case NMCapabilityStateUnavailable: unavailable++; break;
        }
    }
    return @{
        @"gate": NMCompatibilityGateSnapshot(),
        @"gateTrend": NMCompatibilityGateTrendSnapshot(),
        @"capabilities": items,
        @"summary": @{
            @"verified": @(verified),
            @"observed": @(observed),
            @"unavailable": @(unavailable)
        }
    };
}

NSString *NMCapabilityStateTitle(NMCapabilityState state) {
    switch (state) {
        case NMCapabilityStateUnavailable: return @"不可用";
        case NMCapabilityStateObserved: return @"已识别";
        case NMCapabilityStateVerified: return @"已验证";
    }
    return @"未知";
}
