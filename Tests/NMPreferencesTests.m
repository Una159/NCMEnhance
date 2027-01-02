#import "../Sources/Core/NMStrongGlassPolicy.h"
#import <Foundation/Foundation.h>
#import "../Sources/Core/NMPreferences.h"
#include <stdlib.h>

static void Check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL %@", message); exit(1); }
}

static void CheckBarStyle(NSUserDefaults *defaults) {
    NSString *key=@"NCMEnhance.HomeBarAppearance.v1";
    id original=[defaults objectForKey:key];
    id enabled=[defaults objectForKey:NMPreferenceInterfaceTabGlass];
    NMHomeBarStyle base=NMHomeBarDefaultStyle(), top={24,10,100}, low={0,0,25};
    @try {
        [defaults setObject:@{@"side":@14,@"vertical":@5,@"roundness":@60} forKey:key];
        NMHomeBarStyle old=NMHomeBarSavedStyle();
        Check(old.mode==NMBarMaterialStandard && old.renderer==NMBarRendererAutomatic &&
              old.sideInset==14 && old.verticalInset==5 && old.roundness==60,
              @"material upgrade discarded a geometry-only style");
        NMHomeBarStyle clear=old;
        clear.mode=NMBarMaterialClear;
        Check(NMHomeBarSaveStyle(clear,old) && NMHomeBarSavedStyle().mode==NMBarMaterialClear,
              @"clear mode did not persist");
        NSDictionary *previous=@{@"side":@14,@"vertical":@5,@"roundness":@60,@"mode":@1};
        [defaults setObject:previous forKey:key];
        Check(NMHomeBarStyleEqual(clear,NMHomeBarSavedStyle()) && [[defaults objectForKey:key] isEqual:previous],
              @"legacy clear mode changed during renderer upgrade");
        NMHomeBarStyle compatible=clear, native=clear;
        compatible.renderer=NMBarRendererCompatible;
        native.renderer=NMBarRendererNative;
        Check(NMHomeBarSaveStyle(compatible,clear) && NMHomeBarStyleEqual(NMHomeBarSavedStyle(),compatible),
              @"compatibility renderer lost the selected material or geometry");
        Check(!NMHomeBarSaveStyle(native,clear) && NMHomeBarSaveStyle(native,compatible) &&
              NMHomeBarSaveStyle(clear,native),@"renderer-only conflict was missed");
        NMHomeBarStyle blur=clear;
        blur.mode=NMBarMaterialBlur;
        Check(!NMHomeBarSaveStyle(blur,old) && NMHomeBarSaveStyle(blur,clear) &&
              NMHomeBarSavedStyle().mode==NMBarMaterialBlur,@"mode-only conflict was missed");
        NSDictionary *shared=@{@"side":@14,@"vertical":@5,@"roundness":@60,@"mode":@1,@"renderer":@2};
        [defaults setObject:shared forKey:key];
        NMHomeBarStyle migrated=NMHomeBarSavedStyle();
        Check(migrated.mode==NMBarMaterialClear && migrated.playbarMode==NMBarMaterialStandard &&
              migrated.renderer==NMBarRendererCompatible && migrated.playbarRenderer==NMBarRendererCompatible &&
              [[defaults objectForKey:key] isEqual:shared],@"shared renderer upgrade changed a surface");
        NMHomeBarStyle separate=migrated;
        separate.playbarMode=NMBarMaterialClear;
        separate.playbarRenderer=NMBarRendererNative;
        Check(NMHomeBarSaveStyle(separate,migrated) && NMHomeBarStyleEqual(separate,NMHomeBarSavedStyle()) &&
              !NMHomeBarSaveStyle(base,migrated),@"stale edit discarded the new player material");
        NMHomeBarStyle resetTab=NMResetBarSurfaceStyle(separate,NO);
        NMHomeBarStyle resetPlayer=NMResetBarSurfaceStyle(separate,YES);
        Check(NMBarSurfaceStyleEqual(resetTab,base,NO) && NMBarSurfaceStyleEqual(resetTab,separate,YES) &&
              NMBarSurfaceStyleEqual(resetPlayer,base,YES) && NMBarSurfaceStyleEqual(resetPlayer,separate,NO),
              @"reset escaped the selected surface");
        Check(NMHomeBarSaveStyle(resetPlayer,separate) && NMHomeBarStyleEqual(resetPlayer,NMHomeBarSavedStyle()) &&
              NMHomeBarSaveStyle(NMResetBarSurfaceStyle(resetPlayer,NO),resetPlayer) &&
              ![defaults objectForKey:key],@"independent reset or removal of default record failed");
        [defaults removeObjectForKey:key];
        Check(NMHomeBarStyleEqual(base,NMHomeBarSavedStyle()) && ![defaults objectForKey:key],
              @"reading defaults persisted a style");
        Check(NMHomeBarSaveStyle(top,base) && NMHomeBarStyleEqual(top,NMHomeBarSavedStyle()),
              @"upper bounds failed to round-trip");
        Check(!NMHomeBarSaveStyle(low,base) && NMHomeBarStyleEqual(top,NMHomeBarSavedStyle()),
              @"stale style editor replaced a new value");
        Check(NMHomeBarSaveStyle(low,top),@"lower bounds failed");
        NMHomeBarStyle invalid[]={{25,0,25},{-1,3,99},{2,11,90},{1,-1,45},{0,0,24},{0,0,101},
                                  {1,2,50,3},{1,2,50,1,-1},{1,2,50,0,3},
                                  {1,2,50,0,1,3,1},{1,2,50,1,1,0,-1},{1,2,50,2,0,1,3}};
        for (NSUInteger i=0;i<sizeof(invalid)/sizeof(invalid[0]);i++)
            Check(!NMHomeBarSaveStyle(invalid[i],low),@"unbounded inset or radius accepted");
        Check(NMHomeBarSaveStyle(base,low) && ![defaults objectForKey:key],@"default reset retained style");
        for (id bad in @[@"not a style",@{},@{@"side":@8,@"vertical":@1},
            @{@"side":@YES,@"vertical":@3,@"roundness":@90},
            @{@"side":@1.5,@"vertical":@4,@"roundness":@85},
            @{@"side":@18,@"vertical":@"2",@"roundness":@70},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@YES},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@1,@"renderer":@YES},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"renderer":@1.5},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"renderer":@3},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@0,@"renderer":@1,@"playbarMode":@0},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@0,@"renderer":@1,@"playbarRenderer":@2},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@0,@"renderer":@1,
              @"playbarMode":@YES,@"playbarRenderer":@1},
            @{@"side":@10,@"vertical":@2,@"roundness":@70,@"mode":@0,@"renderer":@1,
              @"playbarMode":@0,@"playbarRenderer":@1.5},
            @{@"side":@8,@"vertical":@11,@"roundness":@60}]) {
            [defaults setObject:bad forKey:key];
            Check(NMHomeBarStyleEqual(base,NMHomeBarSavedStyle()) && [[defaults objectForKey:key] isEqual:bad],
                  @"invalid style must fail as a whole without a write");
        }
        id after=[defaults objectForKey:NMPreferenceInterfaceTabGlass];
        Check(enabled==after || [enabled isEqual:after],@"style editing changed the opt-in");
    } @finally {
        if (original) [defaults setObject:original forKey:key];
        else [defaults removeObjectForKey:key];
    }
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
        Check(NMBarHostSDKMajor(@"iphoneos27.2")==27 && NMBarHostSDKMajor(@"iphoneos26")==26 &&
              NMBarHostSDKMajor(@"iphonesimulator18.5")==18 && NMBarHostSDKMajor(@"iPhoneOS17.0.1")==17,
              @"could not parse valid host SDK versions");
        Check(!NMBarHostSDKMajor(nil),@"missing SDK should not impose compatibility");
        for (id bad in @[@YES,NSNull.null,@"",@"iphoneos",@"17.0",@"appletvos18.2",@"iphoneos-17.2",
                         @"iphoneos18.5beta",@"iphonesimulator18..5",@"iphoneos18.5.0.1",@"iphoneos1234"])
            Check(!NMBarHostSDKMajor(bad),@"unexpected host tag selected a renderer");
        CheckBarStyle(defaults);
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
            NMPreferenceInterfaceVerifiedVisualAdapter,NMPreferenceInterfaceTabGlass,
            NMPreferenceInterfacePlaybarGlass,NMPreferenceInterfaceTabShadow,
            NMPreferenceInterfacePlaybarShadow,NMPreferenceInterfacePlayerSoftening,
            NMPreferenceHostNavigationDiagnostics,NMPreferencePlaybackSurfaceDiagnostics];
        NSSet<NSString *> *paused=[NSSet setWithArray:@[NMPreferenceInterfaceHierarchyObserver,NMPreferenceHostNavigationDiagnostics,NMPreferenceAdaptiveSettingsAppearance,NMPreferenceInterfaceVerifiedVisualAdapter,NMPreferenceInterfacePlaybarGlass,NMPreferenceInterfacePlaybarShadow,NMPreferenceInterfacePlayerSoftening,NMPreferencePlaybackSurfaceDiagnostics]];
        Check(keys.count==13,@"all thirteen original independent preferences");
        Check(NMStrongGlassDescriptors().count==11,@"eleven separate strong glass preferences");
        for (NSArray<NSString *> *entry in NMStrongGlassDescriptors()) {
            NSString *key=NMStrongGlassPreferenceKey(entry[0]);
            id old=[defaults objectForKey:key];
            [defaults removeObjectForKey:key];
            Check(!NMPreferenceBool(key,YES),@"strong compatibility starts off");
            [defaults setObject:@2 forKey:key];
            Check(!NMPreferenceBool(key,YES),@"malformed strong scope remains off");
            NMSetPreferenceBool(key,YES);
            Check(NMPreferenceSavedBool(key,NO),@"strong scope stored intent round trips");
            Check(NMPreferenceBool(key,NO)==([entry[0] isEqual:@"strategy"] || [entry[0] isEqual:@"player"]),@"only focused visual scopes accept explicit opt-in");
            if (old) [defaults setObject:old forKey:key]; else [defaults removeObjectForKey:key];
        }
        for (NSString *suffix in @[@"master",@"banner",@"feed",@"search",@"comment",@"podcast",@"share",@"live",@"incentive",@"push_guide",@"promotion"]) {
            NSString *key=[@"NCMEnhance.AdSurface." stringByAppendingString:suffix];
            id old=[defaults objectForKey:key];
            @try {
                [defaults removeObjectForKey:key];
                Check(!NMPreferenceBool(key,YES),@"ad surface is opt-in");
                [defaults setObject:@2 forKey:key];
                Check(!NMPreferenceBool(key,YES),@"invalid ad surface flag is off");
                NMSetPreferenceBool(key,YES);
                Check(NMPreferenceBool(key,NO),@"ad surface explicit enable");
                NMSetPreferenceBool(key,NO);
                Check(!NMPreferenceBool(key,YES),@"ad surface explicit disable");
            } @finally {
                if (old) [defaults setObject:old forKey:key]; else [defaults removeObjectForKey:key];
            }
        }
        NSArray *legacy=@[NMPreferenceInterfaceGlassSurface,NMPreferenceInterfaceFloatingShadow];
        NSArray *split=@[NMPreferenceInterfaceTabGlass,NMPreferenceInterfacePlaybarGlass,
                         NMPreferenceInterfaceTabShadow,NMPreferenceInterfacePlaybarShadow];
        NSMutableDictionary *savedValues=[NSMutableDictionary dictionary];
        NSArray *all=[legacy arrayByAddingObjectsFromArray:split];
        for (NSString *key in all) {
            id old=[defaults objectForKey:key];
            if (old) savedValues[key]=old;
            [defaults removeObjectForKey:key];
        }
        @try {
            for (NSString *key in split) Check(!NMPreferenceBool(key,YES),@"fresh install defaults off");
            [defaults setBool:YES forKey:NMPreferenceInterfaceGlassSurface];
            Check(!NMPreferenceBool(NMPreferenceInterfaceTabGlass,NO) &&
                  !NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO),@"legacy values do not enable focused switches");
            Check(![defaults objectForKey:NMPreferenceInterfaceTabGlass],@"read does not write during layout");
            Check(!NMPreferenceBool(NMPreferenceInterfaceTabShadow,YES) &&
                  !NMPreferenceBool(NMPreferenceInterfacePlaybarShadow,YES),@"glass never enables shadow");
            NMSetPreferenceBool(NMPreferenceInterfaceTabGlass,NO);
            Check(!NMPreferenceBool(NMPreferenceInterfaceTabGlass,YES) &&
                  !NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO),@"explicit tab opt-out wins");
            [defaults setObject:@"yes" forKey:NMPreferenceInterfaceFloatingShadow];
            NMSetPreferenceBool(NMPreferenceInterfacePlaybarShadow,NO);
            Check(!NMPreferenceBool(NMPreferenceInterfaceTabShadow,NO) &&
                  !NMPreferenceBool(NMPreferenceInterfacePlaybarShadow,YES),@"legacy shadow does not enable the focused tab");
            [defaults setObject:@2 forKey:NMPreferenceInterfaceFloatingShadow];
            Check(!NMPreferenceBool(NMPreferenceInterfaceTabShadow,YES),@"malformed legacy value stays off");
            [defaults setObject:@[] forKey:NMPreferenceInterfacePlaybarGlass];
            Check(!NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,YES),@"malformed split value never falls back to enabled");
        } @finally {
            for (NSString *key in all) {
                if (savedValues[key]) [defaults setObject:savedValues[key] forKey:key];
                else [defaults removeObjectForKey:key];
            }
        }
        for (NSString *key in keys) {
            id saved=[defaults objectForKey:key];
            @try {
                [defaults removeObjectForKey:key];
                Check(!NMPreferenceBool(key,YES),@"known feature defaults to disabled");
                [defaults setObject:@{@"unexpected":@YES} forKey:key];
                Check(!NMPreferenceBool(key,YES),@"malformed saved feature stays disabled");
                NMSetPreferenceBool(key,YES);
                Check(NMPreferenceSavedBool(key,NO),@"stored intent round trips even when runtime is paused");
                Check(NMPreferenceIsPaused(key)==[paused containsObject:key],@"focused policy classification");
                Check(NMPreferenceBool(key,NO)==![paused containsObject:key],@"focused opt-in preserved; paused feature stays off");
                NMSetPreferenceBool(key,NO);
                Check(!NMPreferenceSavedBool(key,YES),@"explicit stored opt-out round trips");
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
                        BOOL stored=phase.boolValue && [peer isEqualToString:target];
                        BOOL expected=stored && ![paused containsObject:peer];
                        if (NMPreferenceBool(peer,!expected)!=expected ||
                            ![[defaults objectForKey:peer] isEqual:@(stored)]) {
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
