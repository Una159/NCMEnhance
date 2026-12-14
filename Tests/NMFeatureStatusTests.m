#import <Foundation/Foundation.h>
#import "../Sources/Core/NMFeatureStatus.h"
#include <stdlib.h>

static void Check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
int main(void) {
    @autoreleasepool {
        Check([NMFeatureStatusText(@"interface.glass_surface",NO,2) isEqual:@"已关闭"],@"disabled");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,0) isEqual:@"已开启 · 当前版本不可用"],@"unavailable");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,1) isEqual:@"已开启 · 版本待验证"],@"observed");
        Check([NMFeatureStatusText(@"interface.glass_surface",YES,2) isEqual:@"已开启 · 需已确认组件"],@"approval");
        Check([NMFeatureStatusText(@"experience.launch_ad",YES,2) isEqual:@"已开启 · 实际效果待验证"],@"requested not applied");
        Check(!NMFeatureRequiresComponentApproval(@"interface.navigation_diagnostics"),@"diagnostics is not an effect");
        NSLog(@"Feature status tests passed");
    }
    return 0;
}
