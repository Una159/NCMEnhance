#import <Foundation/Foundation.h>
@interface NMSettingsSectionObjectShape:NSObject
@property(nonatomic,copy,readonly) NSString *ownerClass;
@property(nonatomic,copy,readonly) NSString *selector;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *arguments;
@property(nonatomic,copy,readonly) NSString *returnType;
@property(nonatomic,assign,readonly) BOOL objectOnly;
@property(nonatomic,assign,readonly) BOOL exactOwnershipVerified;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMSettingsSectionObjectShape *NMResolveSettingsSectionObjectShape(NSString *ownerClass,NSString *selector);
