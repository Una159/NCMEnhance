#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const NMConfigurationErrorDomain;
FOUNDATION_EXPORT NSUInteger const NMConfigurationMaximumBytes;

typedef NS_ENUM(NSInteger, NMConfigurationErrorCode) {
    NMConfigurationErrorInvalidData = 1,
    NMConfigurationErrorUnsupportedFormat,
    NMConfigurationErrorInvalidFeatures,
    NMConfigurationErrorNoKnownFeatures,
};

@interface NMConfigurationImport : NSObject
@property(nonatomic,copy,readonly) NSDictionary<NSString *,NSNumber *> *features;
@property(nonatomic,copy,readonly) NSArray<NSString *> *unknownIdentifiers;
@end

// Reads at most the size limit plus one byte before accepting a local backup.
FOUNDATION_EXPORT NSData * _Nullable
NMConfigurationReadFile(NSURL *url, NSError **error);

// Values must be JSON booleans. Unknown identifiers are reported but never applied.
FOUNDATION_EXPORT NMConfigurationImport * _Nullable
NMConfigurationDecode(NSData *data, NSSet<NSString *> *knownIdentifiers, NSError **error);

FOUNDATION_EXPORT NSData * _Nullable
NMConfigurationEncode(NSDictionary<NSString *,NSNumber *> *features, NSError **error);

NS_ASSUME_NONNULL_END
