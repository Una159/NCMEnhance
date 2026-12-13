#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSString * const NMPreferenceAutoSkipLaunchAd;
FOUNDATION_EXPORT NSString * const NMPreferenceInternalAdFilter;
FOUNDATION_EXPORT NSString * const NMPreferencePopupSuppression;
FOUNDATION_EXPORT NSString * const NMPreferenceAdaptiveSettingsAppearance;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceHierarchyObserver;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceVerifiedVisualAdapter;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceGlassSurface;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceFloatingShadow;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfacePlayerSoftening;
FOUNDATION_EXPORT NSString * const NMPreferenceHostNavigationDiagnostics;
FOUNDATION_EXPORT NSString * const NMPreferencePlaybackSurfaceDiagnostics;
BOOL NMPreferenceBool(NSString *key, BOOL defaultValue);
void NMSetPreferenceBool(NSString *key, BOOL value);
