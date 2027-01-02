#import "NMPreferences.h"
NSString * const NMPreferenceAutoSkipLaunchAd = @"UNA.AutoSkipLaunchAd";
NSString * const NMPreferenceInternalAdFilter = @"NCMEnhance.InternalAdFilter";
NSString * const NMPreferencePopupSuppression = @"NCMEnhance.PopupSuppression";
NSString * const NMPreferenceAdaptiveSettingsAppearance = @"NCMEnhance.AdaptiveSettingsAppearance";
NSString * const NMPreferenceInterfaceHierarchyObserver = @"NCMEnhance.InterfaceHierarchyObserver";
NSString * const NMPreferenceInterfaceVerifiedVisualAdapter = @"NCMEnhance.InterfaceVerifiedVisualAdapter";
NSString * const NMPreferenceInterfaceTabGlass = @"NCMEnhance.InterfaceTabGlass";
NSString * const NMPreferenceInterfacePlaybarGlass = @"NCMEnhance.InterfacePlaybarGlass";
NSString * const NMPreferenceInterfaceTabShadow = @"NCMEnhance.InterfaceTabShadow";
NSString * const NMPreferenceInterfacePlaybarShadow = @"NCMEnhance.InterfacePlaybarShadow";
NSString * const NMPreferenceInterfaceGlassSurface = @"NCMEnhance.InterfaceGlassSurface";
NSString * const NMPreferenceInterfaceFloatingShadow = @"NCMEnhance.InterfaceFloatingShadow";
NSString * const NMPreferenceInterfacePlayerSoftening = @"NCMEnhance.InterfacePlayerSoftening";
NSString * const NMPreferenceHostNavigationDiagnostics = @"NCMEnhance.HostNavigationDiagnostics";
NSString * const NMPreferencePlaybackSurfaceDiagnostics = @"NCMEnhance.PlaybackSurfaceDiagnostics";

// Feature preferences default to disabled even when an older call site
// requests a different fallback. Keep that policy in a single place.
static NSSet<NSString *> *NMOptInPreferenceKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys=[NSSet setWithArray:@[
            NMPreferenceAutoSkipLaunchAd,
            NMPreferenceInternalAdFilter,
            NMPreferencePopupSuppression,
            NMPreferenceAdaptiveSettingsAppearance,
            NMPreferenceInterfaceHierarchyObserver,
            NMPreferenceInterfaceVerifiedVisualAdapter,
            NMPreferenceInterfaceTabGlass,
            NMPreferenceInterfacePlaybarGlass,
            NMPreferenceInterfaceTabShadow,
            NMPreferenceInterfacePlaybarShadow,
            NMPreferenceInterfaceGlassSurface,
            NMPreferenceInterfaceFloatingShadow,
            NMPreferenceInterfacePlayerSoftening,
            NMPreferenceHostNavigationDiagnostics,
            NMPreferencePlaybackSurfaceDiagnostics
        ]];
    });
    return keys;
}

// Focused development profile: suppress retired/non-target visuals while
// preserving their stored values for rollback. Explicit current tab choices
// remain independent. Legacy aggregate toggles cannot re-enable a new switch.
BOOL NMPreferenceIsPaused(NSString *key) {
    if (!key.length) return NO;
    static NSSet<NSString *> *paused;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        paused=[NSSet setWithArray:@[
            NMPreferenceInterfaceHierarchyObserver,
            NMPreferenceHostNavigationDiagnostics,
            NMPreferenceAdaptiveSettingsAppearance,
            NMPreferenceInterfaceVerifiedVisualAdapter,
            NMPreferenceInterfacePlaybarGlass,
            NMPreferenceInterfacePlaybarShadow,
            NMPreferenceInterfaceGlassSurface,
            NMPreferenceInterfaceFloatingShadow,
            NMPreferenceInterfacePlayerSoftening,
            NMPreferencePlaybackSurfaceDiagnostics
        ]];
    });
    return [paused containsObject:key] ||
        ([key hasPrefix:@"NCMEnhance.StrongGlass."] &&
         ![key isEqualToString:@"NCMEnhance.StrongGlass.strategy"] &&
         ![key isEqualToString:@"NCMEnhance.StrongGlass.player"]);
}

BOOL NMPreferenceSavedBool(NSString *key, BOOL defaultValue) {
    if (!key.length) return defaultValue;
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    id value=[defaults objectForKey:key];
    // Preferences can survive upgrades or contain values written by older
    // versions. Never send boolValue to an arbitrary stored object.
    if ([value isKindOfClass:NSNumber.class]) {
        if ([NMOptInPreferenceKeys() containsObject:key] || ([key hasPrefix:@"NCMEnhance.StrongGlass."] || [key hasPrefix:@"NCMEnhance.AdSurface."])) return [value isEqualToNumber:@1];
        return [value boolValue];
    }
    if ([value isKindOfClass:NSString.class]) {
        NSString *text=[[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
        if ([text isEqualToString:@"yes"] || [text isEqualToString:@"true"] || [text isEqualToString:@"1"]) return YES;
        if ([text isEqualToString:@"no"] || [text isEqualToString:@"false"] || [text isEqualToString:@"0"]) return NO;
    }
    return ([NMOptInPreferenceKeys() containsObject:key] || ([key hasPrefix:@"NCMEnhance.StrongGlass."] || [key hasPrefix:@"NCMEnhance.AdSurface."])) ? NO : defaultValue;
}

BOOL NMPreferenceBool(NSString *key, BOOL defaultValue) {
    return !NMPreferenceIsPaused(key) && NMPreferenceSavedBool(key, defaultValue);
}

void NMSetPreferenceBool(NSString *key, BOOL value) {
    if (key.length) [NSUserDefaults.standardUserDefaults setBool:value forKey:key];
}

static NSString *const NMHomeStyleKey=@"NCMEnhance.HomeBarAppearance.v1";

NSInteger NMBarHostSDKMajor(id sdkName) {
    if (![sdkName isKindOfClass:NSString.class] || [sdkName length]>40) return 0;
    NSString *name=[sdkName lowercaseString];
    NSString *prefix=[name hasPrefix:@"iphoneos"] ? @"iphoneos" : @"iphonesimulator";
    if (![name hasPrefix:prefix]) return 0;
    NSArray<NSString *> *parts=[[name substringFromIndex:prefix.length] componentsSeparatedByString:@"."];
    if (parts.count>3) return 0;
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    for (NSString *part in parts) {
        if (!part.length || part.length>3 || [part rangeOfCharacterFromSet:invalid].location!=NSNotFound) return 0;
    }
    return parts.firstObject.integerValue;
}

NMHomeBarStyle NMHomeBarDefaultStyle(void) {
    return (NMHomeBarStyle){11,3,100,NMBarMaterialStandard,NMBarRendererAutomatic,
                                     NMBarMaterialStandard,NMBarRendererAutomatic};
}

BOOL NMBarSurfaceStyleEqual(NMHomeBarStyle a, NMHomeBarStyle b, BOOL playbar) {
    if (playbar) return a.playbarMode==b.playbarMode && a.playbarRenderer==b.playbarRenderer;
    return a.sideInset==b.sideInset && a.verticalInset==b.verticalInset && a.roundness==b.roundness &&
        a.mode==b.mode && a.renderer==b.renderer;
}

BOOL NMHomeBarStyleEqual(NMHomeBarStyle a, NMHomeBarStyle b) {
    return NMBarSurfaceStyleEqual(a,b,NO) && NMBarSurfaceStyleEqual(a,b,YES);
}

NMHomeBarStyle NMResetBarSurfaceStyle(NMHomeBarStyle style, BOOL playbar) {
    NMHomeBarStyle defaults=NMHomeBarDefaultStyle();
    NMHomeBarStyle result=playbar ? style : defaults;
    result.playbarMode=playbar ? defaults.playbarMode : style.playbarMode;
    result.playbarRenderer=playbar ? defaults.playbarRenderer : style.playbarRenderer;
    return result;
}

static BOOL NMValidBarMaterial(NMBarMaterialMode mode, NMBarRenderer renderer) {
    return mode>=NMBarMaterialStandard && mode<=NMBarMaterialBlur &&
        renderer>=NMBarRendererAutomatic && renderer<=NMBarRendererCompatible;
}

static BOOL NMHomeBarValidStyle(NMHomeBarStyle style) {
    return style.sideInset>=0 && style.sideInset<=24 && style.verticalInset>=0 &&
        style.verticalInset<=10 && style.roundness>=25 && style.roundness<=100 &&
        NMValidBarMaterial(style.mode,style.renderer) &&
        NMValidBarMaterial(style.playbarMode,style.playbarRenderer);
}

NMHomeBarStyle NMHomeBarSavedStyle(void) {
    NSDictionary *values=[NSUserDefaults.standardUserDefaults dictionaryForKey:NMHomeStyleKey];
    // Treat an incomplete or malformed style as a unit. Never write defaults
    // from a read, even when an older client left an incompatible value.
    // Older versions used the tab renderer for both surfaces and forced
    // the player to standard. A partial pair is an invalid new record.
    BOOL split=values[@"playbarMode"]!=nil;
    if (split!=(values[@"playbarRenderer"]!=nil)) return NMHomeBarDefaultStyle();
    for (NSString *key in @[@"side",@"vertical",@"roundness",@"mode",@"renderer",@"playbarMode",@"playbarRenderer"]) {
        NSNumber *value=values[key];
        if (!split && !value && ([key isEqual:@"mode"] || [key isEqual:@"renderer"] ||
            [key isEqual:@"playbarMode"] || [key isEqual:@"playbarRenderer"])) continue;
        if (![value isKindOfClass:NSNumber.class] || value.class==[@YES class] ||
            !(value.doubleValue>=0 && value.doubleValue<=100) ||
            value.doubleValue!=value.integerValue) return NMHomeBarDefaultStyle();
    }
    NMHomeBarStyle style={[values[@"side"] integerValue],[values[@"vertical"] integerValue],
                          [values[@"roundness"] integerValue],[values[@"mode"] integerValue],
                          [values[@"renderer"] integerValue],[values[@"playbarMode"] integerValue],
                          [values[split ? @"playbarRenderer" : @"renderer"] integerValue]};
    return NMHomeBarValidStyle(style) ? style : NMHomeBarDefaultStyle();
}

BOOL NMHomeBarSaveStyle(NMHomeBarStyle draft, NMHomeBarStyle expected) {
    if (!NSThread.isMainThread || !NMHomeBarValidStyle(draft) ||
        !NMHomeBarStyleEqual(expected,NMHomeBarSavedStyle())) return NO;
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    if (NMHomeBarStyleEqual(draft,NMHomeBarDefaultStyle())) {
        [defaults removeObjectForKey:NMHomeStyleKey];
    } else {
        [defaults setObject:@{@"side":@(draft.sideInset),@"vertical":@(draft.verticalInset),
                              @"roundness":@(draft.roundness),@"mode":@(draft.mode),
                              @"renderer":@(draft.renderer),@"playbarMode":@(draft.playbarMode),
                              @"playbarRenderer":@(draft.playbarRenderer)} forKey:NMHomeStyleKey];
    }
    return NMHomeBarStyleEqual(NMHomeBarSavedStyle(),draft);
}
