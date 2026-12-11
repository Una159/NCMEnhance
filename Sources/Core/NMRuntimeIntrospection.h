#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface NMRuntimeMethodInfo : NSObject
@property(nonatomic,copy,readonly) NSString *selectorName;
@property(nonatomic,copy,readonly) NSString *typeEncoding;
@property(nonatomic,assign,readonly) BOOL classMethod;
- (instancetype)initWithSelectorName:(NSString *)selectorName
                        typeEncoding:(NSString *)typeEncoding
                         classMethod:(BOOL)classMethod;
@end

@interface NMRuntimeClassInfo : NSObject
@property(nonatomic,copy,readonly) NSString *requestedName;
@property(nonatomic,copy,readonly) NSString *resolvedName;
@property(nonatomic,assign,readonly) BOOL available;
@property(nonatomic,copy,readonly) NSArray<NMRuntimeMethodInfo *> *instanceMethods;
@property(nonatomic,copy,readonly) NSArray<NMRuntimeMethodInfo *> *classMethods;
@property(nonatomic,copy,readonly) NSArray<NSString *> *properties;
@property(nonatomic,copy,readonly) NSArray<NSString *> *ivars;
+ (instancetype)inspectClassNamed:(NSString *)name;
- (BOOL)hasInstanceSelector:(SEL)selector;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT Class NMRuntimeResolveFirstClass(NSArray<NSString *> *names);
FOUNDATION_EXPORT NSArray<NSString *> *NMRuntimeClassCandidatesForSettings(void);
FOUNDATION_EXPORT NSArray<NSString *> *NMRuntimeClassCandidatesForSettingsCell(void);
FOUNDATION_EXPORT NSArray<NSString *> *NMRuntimeClassCandidatesForSettingsFrame(void);
FOUNDATION_EXPORT NSDictionary *NMRuntimeSettingsCapabilitySnapshot(void);
