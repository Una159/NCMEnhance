#import <Foundation/Foundation.h>

@interface NMRuntimeFingerprint : NSObject
@property(nonatomic,copy,readonly) NSString *bundleIdentifier;
@property(nonatomic,copy,readonly) NSString *appVersion;
@property(nonatomic,copy,readonly) NSString *buildVersion;
@property(nonatomic,copy,readonly) NSString *settingsControllerClass;
@property(nonatomic,copy,readonly) NSString *settingsCellClass;
@property(nonatomic,copy,readonly) NSString *settingsFrameClass;
@property(nonatomic,copy,readonly) NSArray<NSString *> *modelClasses;
@property(nonatomic,copy,readonly) NSArray<NSString *> *sectionSelectors;
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,assign,readonly) BOOL complete;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMRuntimeFingerprint *NMCaptureRuntimeFingerprint(void);
FOUNDATION_EXPORT NSString *NMRuntimeFingerprintIdentifier(void);
