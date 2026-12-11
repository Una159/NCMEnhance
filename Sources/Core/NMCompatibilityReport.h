#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMCompatibilityGrade) {
    NMCompatibilityGradeUnknown = 0,
    NMCompatibilityGradeReady,
    NMCompatibilityGradePartial,
    NMCompatibilityGradeUnsafe,
};

@interface NMCompatibilityReport : NSObject
@property(nonatomic,assign,readonly) NMCompatibilityGrade grade;
@property(nonatomic,copy,readonly) NSString *summary;
@property(nonatomic,copy,readonly) NSArray<NSString *> *readyCapabilities;
@property(nonatomic,copy,readonly) NSArray<NSString *> *limitedCapabilities;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockingIssues;
@property(nonatomic,copy,readonly) NSDictionary *details;
+ (instancetype)capture;
- (NSDictionary *)dictionaryRepresentation;
- (NSString *)textRepresentation;
@end

FOUNDATION_EXPORT NSString *NMCompatibilityGradeTitle(NMCompatibilityGrade grade);
