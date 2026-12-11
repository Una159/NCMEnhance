#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMCompatibilityState) {
    NMCompatibilityStateUnavailable = 0,
    NMCompatibilityStateObserved,
    NMCompatibilityStateVerified
};

FOUNDATION_EXPORT NMCompatibilityState NMCompatibilityStateForClass(NSString *className);
FOUNDATION_EXPORT BOOL NMCompatibilityClassAvailable(NSString *className);
FOUNDATION_EXPORT void NMCompatibilityLogSnapshot(void);
