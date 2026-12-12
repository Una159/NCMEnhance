#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSString * const NMPreferenceAutoSkipLaunchAd;
FOUNDATION_EXPORT NSString * const NMPreferenceInternalAdFilter;
FOUNDATION_EXPORT NSString * const NMPreferencePopupSuppression;
BOOL NMPreferenceBool(NSString *key, BOOL defaultValue);
void NMSetPreferenceBool(NSString *key, BOOL value);
FOUNDATION_EXPORT NSString * const NMPreferenceAdaptiveSettingsAppearance;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceHierarchyObserver;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceVerifiedVisualAdapter;
