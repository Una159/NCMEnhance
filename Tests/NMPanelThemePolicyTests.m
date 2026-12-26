#import <Foundation/Foundation.h>
#import "../Sources/Core/NMPanelThemePolicy.h"
#include <stdlib.h>
#include <math.h>
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
int main(void) {
    @autoreleasepool {
        NSDictionary *defaults=NMPanelThemeDefaults();
        Check(![defaults[@"enabled"] boolValue],@"opt-in by default");
        Check([NMPanelThemeNormalize(nil) isEqual:defaults],@"missing values recover defaults");
        NSString *shared=@"12345678-1234-1234-1234-123456789ABC.jpg";
        NSString *dark=@"12345678-1234-1234-1234-123456789ABD.jpg";
        Check(NMPanelThemeAssetNameValid(shared),@"valid local asset");
        Check(!NMPanelThemeAssetNameValid(@"../wall.jpg"),@"path traversal rejected");
        NSDictionary *normalized=NMPanelThemeNormalize(@{@"enabled":@YES,@"shared":shared,@"dark":dark,
            @"light":@"../../secret.jpg",@"radius":@999,@"opacity":@0,@"blur":@(NAN),@"zoom":@8,@"offsetX":@(-8),@"private":@"ignored"});
        Check([normalized[@"radius"] doubleValue]==36 && [normalized[@"opacity"] doubleValue]==0.1,@"geometry clamped");
        Check([normalized[@"blur"] doubleValue]==0.20 && [normalized[@"zoom"] doubleValue]==2,@"nonfinite rejected and zoom clamped");
        Check([normalized[@"offsetX"] doubleValue]==-1 && !normalized[@"private"] && !normalized[@"light"],@"invalid keys eliminated");
        Check([NMPanelThemeAssetForAppearance(normalized,NO) isEqual:shared],@"shared fallback");
        Check([NMPanelThemeAssetForAppearance(normalized,YES) isEqual:dark],@"dark override");
        Check([NMPanelThemeNormalize(normalized) isEqual:normalized],@"normalization idempotent");
        NSLog(@"Panel theme policy tests passed");
    }
    return 0;
}
