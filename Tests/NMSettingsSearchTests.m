#import <Foundation/Foundation.h>
#import "../Sources/Core/NMSettingsSearch.h"
#include <stdlib.h>
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
int main(void) {
    @autoreleasepool {
        NSArray *fields=@[@"底栏与播放条玻璃效果",@"界面优化",@"interface.glass_surface"];
        Check(NMSettingsSearchTerms(@"  \n ").count==0,@"empty terms");
        Check(NMSettingsSearchMatches(NMSettingsSearchTerms(@"底栏 glass"),fields),@"terms across fields");
        Check(NMSettingsSearchMatches(NMSettingsSearchTerms(@"GLASS"),fields),@"case insensitive");
        Check(!NMSettingsSearchMatches(NMSettingsSearchTerms(@"底栏 missing"),fields),@"all terms required");
        Check(!NMSettingsSearchMatches(NMSettingsSearchTerms(@"unknown"),fields),@"no match");
        Check(NMSettingsSearchMatches(@[],fields),@"empty query");
        Check(NMSettingsSearchMatches(@[@"cafe"],@[@"Café"]),@"diacritic insensitive");
        NSLog(@"Settings search tests passed");
    }
    return 0;
}
