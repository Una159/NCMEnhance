#import "NMPreferences.h"
NSString * const NMPreferenceAutoSkipLaunchAd = @"UNA.AutoSkipLaunchAd";
NSString * const NMPreferenceInternalAdFilter = @"NCMEnhance.InternalAdFilter";
NSString * const NMPreferencePopupSuppression = @"NCMEnhance.PopupSuppression";
NSString * const NMPreferenceAdaptiveSettingsAppearance = @"NCMEnhance.AdaptiveSettingsAppearance";
NSString * const NMPreferenceInterfaceHierarchyObserver = @"NCMEnhance.InterfaceHierarchyObserver";
NSString * const NMPreferenceInterfaceVerifiedVisualAdapter = @"NCMEnhance.InterfaceVerifiedVisualAdapter";
NSString * const NMPreferenceInterfaceGlassSurface = @"NCMEnhance.InterfaceGlassSurface";
NSString * const NMPreferenceInterfaceFloatingShadow = @"NCMEnhance.InterfaceFloatingShadow";
NSString * const NMPreferenceInterfacePlayerSoftening = @"NCMEnhance.InterfacePlayerSoftening";
NSString * const NMPreferenceHostNavigationDiagnostics = @"NCMEnhance.HostNavigationDiagnostics";
NSString * const NMPreferencePlaybackSurfaceDiagnostics = @"NCMEnhance.PlaybackSurfaceDiagnostics";
BOOL NMPreferenceBool(NSString *key, BOOL defaultValue) { id value=[NSUserDefaults.standardUserDefaults objectForKey:key]; return value ? [value boolValue] : defaultValue; }
void NMSetPreferenceBool(NSString *key, BOOL value) { [NSUserDefaults.standardUserDefaults setBool:value forKey:key]; }
