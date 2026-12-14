#import <Foundation/Foundation.h>
#import "../Sources/Core/NMPreferences.h"
#include <stdlib.h>

static void Check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL %@", message); exit(1); }
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
        NSString *generic=[@"NCMEnhance.test." stringByAppendingString:NSUUID.UUID.UUIDString];
        Check(NMPreferenceBool(generic,YES),@"unknown key uses requested true default");
        Check(!NMPreferenceBool(generic,NO),@"unknown key uses requested false default");
        Check(NMPreferenceBool(@"",YES),@"empty key uses fallback");
        NMSetPreferenceBool(@"",YES);
        NMSetPreferenceBool(generic,YES);
        Check(NMPreferenceBool(generic,NO),@"persisted enabled flag");
        NMSetPreferenceBool(generic,NO);
        Check(!NMPreferenceBool(generic,YES),@"persisted disabled flag");
        [defaults setObject:@" TRUE " forKey:generic];
        Check(NMPreferenceBool(generic,NO),@"legacy true string");
        [defaults setObject:@"false" forKey:generic];
        Check(!NMPreferenceBool(generic,YES),@"legacy false string");
        [defaults setObject:@[@"invalid"] forKey:generic];
        Check(NMPreferenceBool(generic,YES),@"invalid collection uses fallback");
        [defaults setObject:@"unknown" forKey:generic];
        Check(!NMPreferenceBool(generic,NO),@"unknown string uses fallback");
        [defaults removeObjectForKey:generic];

        NSArray<NSString *> *keys=@[NMPreferenceAutoSkipLaunchAd,
            NMPreferenceInternalAdFilter,NMPreferencePopupSuppression,
            NMPreferenceAdaptiveSettingsAppearance,NMPreferenceInterfaceHierarchyObserver,
            NMPreferenceInterfaceVerifiedVisualAdapter,NMPreferenceInterfaceGlassSurface,
            NMPreferenceInterfaceFloatingShadow,NMPreferenceInterfacePlayerSoftening,
            NMPreferenceHostNavigationDiagnostics,NMPreferencePlaybackSurfaceDiagnostics];
        for (NSString *key in keys) {
            id saved=[defaults objectForKey:key];
            @try {
                [defaults removeObjectForKey:key];
                Check(!NMPreferenceBool(key,YES),@"known feature defaults to disabled");
                [defaults setObject:@{@"unexpected":@YES} forKey:key];
                Check(!NMPreferenceBool(key,YES),@"malformed saved feature stays disabled");
                NMSetPreferenceBool(key,YES);
                Check(NMPreferenceBool(key,NO),@"explicit enabled feature preserved");
                NMSetPreferenceBool(key,NO);
                Check(!NMPreferenceBool(key,YES),@"explicit disabled feature preserved");
            } @finally {
                if (saved) [defaults setObject:saved forKey:key];
                else [defaults removeObjectForKey:key];
            }
        }
        Check([NSSet setWithArray:keys].count==keys.count,@"feature keys must be unique");
        NSMutableDictionary *snapshot=[NSMutableDictionary dictionary];
        for (NSString *key in keys) {
            id value=[defaults objectForKey:key];
            if (value) snapshot[key]=value;
        }
        NSString *failure=nil;
        @try {
            for (NSString *key in keys) NMSetPreferenceBool(key,NO);
            for (NSString *target in keys) {
                for (NSNumber *phase in @[@YES,@NO]) {
                    NMSetPreferenceBool(target,phase.boolValue);
                    for (NSString *peer in keys) {
                        BOOL expected=phase.boolValue && [peer isEqualToString:target];
                        if (NMPreferenceBool(peer,!expected)!=expected ||
                            ![[defaults objectForKey:peer] isEqual:@(expected)]) {
                            failure=[NSString stringWithFormat:@"%@=%@ affected %@; expected %d",
                                     target,phase,peer,(int)expected];
                            break;
                        }
                    }
                    if (failure) break;
                }
                if (failure) break;
                NSLog(@"PASS isolated enable and reset: %@",target);
            }
        } @finally {
            for (NSString *key in keys) {
                if (snapshot[key]) [defaults setObject:snapshot[key] forKey:key];
                else [defaults removeObjectForKey:key];
            }
        }
        Check(!failure,failure ?: @"feature isolation");
        NSLog(@"Preference tests passed");
    }
    return 0;
}
