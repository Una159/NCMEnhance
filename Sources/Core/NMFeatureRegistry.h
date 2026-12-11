#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMFeatureCategory) {
    NMFeatureCategoryExperience = 0,
    NMFeatureCategoryInterface,
    NMFeatureCategoryDiagnostics,
};

typedef NS_ENUM(NSUInteger, NMFeatureAvailability) {
    NMFeatureAvailabilityUnavailable = 0,
    NMFeatureAvailabilityObserved,
    NMFeatureAvailabilityReady,
};

@interface NMFeatureDescriptor : NSObject
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *featureDescription;
@property(nonatomic,copy,readonly) NSString *preferenceKey;
@property(nonatomic,assign,readonly) BOOL defaultEnabled;
@property(nonatomic,assign,readonly) NMFeatureCategory category;
@property(nonatomic,assign,readonly) NMFeatureAvailability availability;
@property(nonatomic,copy,readonly) NSArray<NSString *> *requiredClasses;
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                featureDescription:(NSString *)featureDescription
                     preferenceKey:(NSString *)preferenceKey
                    defaultEnabled:(BOOL)defaultEnabled
                          category:(NMFeatureCategory)category
                      availability:(NMFeatureAvailability)availability
                   requiredClasses:(NSArray<NSString *> *)requiredClasses;
@end

FOUNDATION_EXPORT NSArray<NMFeatureDescriptor *> *NMAllFeatures(void);
FOUNDATION_EXPORT NSArray<NMFeatureDescriptor *> *NMFeaturesInCategory(NMFeatureCategory category);
FOUNDATION_EXPORT NMFeatureDescriptor *NMFeatureWithIdentifier(NSString *identifier);
FOUNDATION_EXPORT BOOL NMFeatureIsEnabled(NMFeatureDescriptor *feature);
FOUNDATION_EXPORT void NMSetFeatureEnabled(NMFeatureDescriptor *feature, BOOL enabled);
FOUNDATION_EXPORT NSString *NMFeatureCategoryTitle(NMFeatureCategory category);
FOUNDATION_EXPORT NSString *NMFeatureAvailabilityTitle(NMFeatureAvailability availability);
