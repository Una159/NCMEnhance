#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, NMNativeSettingsBridgeState) {
    NMNativeSettingsBridgeStateUnavailable = 0,
    NMNativeSettingsBridgeStateObserving,
    NMNativeSettingsBridgeStateCandidate,
    NMNativeSettingsBridgeStateVerified,
    NMNativeSettingsBridgeStateBlocked,
};

@interface NMNativeSettingsBridgeDecision : NSObject
@property(nonatomic,assign,readonly) NMNativeSettingsBridgeState state;
@property(nonatomic,assign,readonly) BOOL mayConstructNativeCell;
@property(nonatomic,assign,readonly) BOOL mayMutateNativeSections;
@property(nonatomic,assign,readonly) BOOL shouldUseFallback;
@property(nonatomic,copy,readonly) NSString *reason;
@property(nonatomic,copy,readonly) NSArray<NSString *> *evidence;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end

@interface NMNativeSettingsBridge : NSObject
+ (instancetype)sharedBridge;
- (NMNativeSettingsBridgeDecision *)evaluateHost:(UIViewController *)host;
- (BOOL)attachToHostIfVerified:(UIViewController *)host;
- (void)recordVerifiedInitializer:(NSString *)selector
                        cellClass:(NSString *)cellClass
                       modelClass:(NSString *)modelClass;
- (void)recordVerifiedSectionMutationSelector:(NSString *)selector;
- (NSDictionary *)diagnosticSnapshot;
@end

FOUNDATION_EXPORT NSString *NMNativeSettingsBridgeStateTitle(NMNativeSettingsBridgeState state);
