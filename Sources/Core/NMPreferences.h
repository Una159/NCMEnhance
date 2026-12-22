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
BOOL NMPreferenceBool(NSString *key, BOOL defaultValue);
void NMSetPreferenceBool(NSString *key, BOOL value);

// Local appearance is deliberately separate from the switch-only backup.
typedef NS_ENUM(NSInteger, NMBarMaterialMode) {
    NMBarMaterialStandard=0,
    NMBarMaterialClear=1,
    NMBarMaterialBlur=2
};

typedef struct {
    NSInteger sideInset;
    NSInteger verticalInset;
    NSInteger roundness;
    NMBarMaterialMode mode;
} NMHomeBarStyle;

FOUNDATION_EXPORT NMHomeBarStyle NMHomeBarDefaultStyle(void);
FOUNDATION_EXPORT NMHomeBarStyle NMHomeBarSavedStyle(void);
FOUNDATION_EXPORT BOOL NMHomeBarStyleEqual(NMHomeBarStyle lhs, NMHomeBarStyle rhs);
FOUNDATION_EXPORT BOOL NMHomeBarSaveStyle(NMHomeBarStyle draft, NMHomeBarStyle expected);
