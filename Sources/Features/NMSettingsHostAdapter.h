#import <UIKit/UIKit.h>
@class NMNativeSettingsProbeResult;

typedef NS_ENUM(NSUInteger, NMSettingsHostKind) {
    NMSettingsHostKindUnknown = 0,
    NMSettingsHostKindBNUser,
    NMSettingsHostKindLegacy,
    NMSettingsHostKindDetected,
};

FOUNDATION_EXPORT BOOL NMSettingsHostLooksLikeSettings(UIViewController *host);
FOUNDATION_EXPORT BOOL NMSettingsHostMayContainSettingsEvidence(UIViewController *host);
FOUNDATION_EXPORT NSDictionary *NMSettingsHostDiscoverySnapshot(void);

@interface NMSettingsHostAdapter : NSObject
@property(nonatomic,weak,readonly) UIViewController *host;
@property(nonatomic,assign,readonly) NMSettingsHostKind kind;
@property(nonatomic,copy,readonly) NSString *runtimeClassName;
@property(nonatomic,strong,readonly) NMNativeSettingsProbeResult *lastProbeResult;
+ (instancetype)adapterForHost:(UIViewController *)host;
+ (Class)preferredSettingsControllerClass;
+ (NSArray<NSString *> *)knownSettingsControllerClassNames;
- (BOOL)isSupportedHost;
- (void)markAttached;
- (BOOL)isAttached;
- (void)openEnhanceSettings;
- (NMNativeSettingsProbeResult *)probeNativeSettings;
- (NSDictionary<NSString *,id> *)diagnosticDictionary;
@end
