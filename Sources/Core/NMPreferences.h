#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSString * const NMPreferenceAutoSkipLaunchAd;
FOUNDATION_EXPORT NSString * const NMPreferenceInternalAdFilter;
FOUNDATION_EXPORT NSString * const NMPreferencePopupSuppression;
FOUNDATION_EXPORT NSString * const NMPreferenceAdaptiveSettingsAppearance;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceHierarchyObserver;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceVerifiedVisualAdapter;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceTabGlass;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfacePlaybarGlass;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceTabShadow;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfacePlaybarShadow;
// Legacy keys are read only as fallbacks for existing installations.
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceGlassSurface;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfaceFloatingShadow;
FOUNDATION_EXPORT NSString * const NMPreferenceInterfacePlayerSoftening;
FOUNDATION_EXPORT NSString * const NMPreferenceHostNavigationDiagnostics;
FOUNDATION_EXPORT NSString * const NMPreferencePlaybackSurfaceDiagnostics;
// Saved intent and effective runtime state are independent for paused features.
BOOL NMPreferenceSavedBool(NSString *key, BOOL defaultValue);
BOOL NMPreferenceIsPaused(NSString *key);
BOOL NMPreferenceBool(NSString *key, BOOL defaultValue);
void NMSetPreferenceBool(NSString *key, BOOL value);

// Local appearance is deliberately separate from the switch-only backup.
typedef NS_ENUM(NSInteger, NMBarMaterialMode) {
    NMBarMaterialStandard=0,
    NMBarMaterialClear=1,
    NMBarMaterialBlur=2
};

// Both surfaces can select a renderer independently. Only the home
// tab bar supplies capsule geometry. A mini player keeps its host frame.
typedef NS_ENUM(NSInteger, NMBarRenderer) {
    NMBarRendererAutomatic=0,
    NMBarRendererNative=1,
    NMBarRendererCompatible=2
};

typedef struct {
    NSInteger sideInset;
    NSInteger verticalInset;
    NSInteger roundness;
    NMBarMaterialMode mode;
    NMBarRenderer renderer;
    NMBarMaterialMode playbarMode;
    NMBarRenderer playbarRenderer;
} NMHomeBarStyle;

FOUNDATION_EXPORT NMHomeBarStyle NMHomeBarDefaultStyle(void);
// Read the application SDK tag, never the plugin's compile-time SDK.
// Missing and unrecognized tags have no bearing on rendering policy.
FOUNDATION_EXPORT NSInteger NMBarHostSDKMajor(id sdkName);
FOUNDATION_EXPORT NMHomeBarStyle NMHomeBarSavedStyle(void);
FOUNDATION_EXPORT BOOL NMBarSurfaceStyleEqual(NMHomeBarStyle lhs, NMHomeBarStyle rhs, BOOL playbar);
FOUNDATION_EXPORT NMHomeBarStyle NMResetBarSurfaceStyle(NMHomeBarStyle style, BOOL playbar);
FOUNDATION_EXPORT BOOL NMHomeBarStyleEqual(NMHomeBarStyle lhs, NMHomeBarStyle rhs);
FOUNDATION_EXPORT BOOL NMHomeBarSaveStyle(NMHomeBarStyle draft, NMHomeBarStyle expected);
