#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSDictionary *NMPanelThemeDefaults(void);
FOUNDATION_EXPORT NSDictionary *NMPanelThemeNormalize(NSDictionary *value);
FOUNDATION_EXPORT BOOL NMPanelThemeAssetNameValid(NSString *name);
FOUNDATION_EXPORT NSString *NMPanelThemeAssetForAppearance(NSDictionary *value, BOOL dark);
