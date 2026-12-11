#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, NMSettingsHostKind) {
    NMSettingsHostKindUnknown = 0,
    NMSettingsHostKindBNUser,
    NMSettingsHostKindLegacy,
};

@interface NMSettingsHostAdapter : NSObject
@property(nonatomic,weak,readonly) UIViewController *host;
@property(nonatomic,assign,readonly) NMSettingsHostKind kind;
@property(nonatomic,copy,readonly) NSString *runtimeClassName;
+ (instancetype)adapterForHost:(UIViewController *)host;
+ (Class)preferredSettingsControllerClass;
+ (NSArray<NSString *> *)knownSettingsControllerClassNames;
- (BOOL)isSupportedHost;
- (void)markAttached;
- (BOOL)isAttached;
- (void)openEnhanceSettings;
- (NSDictionary<NSString *,id> *)diagnosticDictionary;
@end
