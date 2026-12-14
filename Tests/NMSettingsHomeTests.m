#import <Foundation/Foundation.h>
#import "../Sources/Core/NMSettingsHome.h"
#include <stdlib.h>
static void Check(BOOL ok,NSString *message) { if (!ok) { NSLog(@"FAIL %@",message); exit(1); } }
int main(void) {
    @autoreleasepool {
        NSArray *sections=NMSettingsHomeSections();
        Check(sections.count==NMSettingsHomeSectionTitles().count,@"section titles");
        Check([sections[0] count]==2 && [sections[1] count]==1 && [sections[2] count]==4,@"section rows");
        Check(NMSettingsHomeItemAt(0,0).action==NMSettingsHomeActionExperience,@"experience");
        Check(NMSettingsHomeItemAt(0,1).action==NMSettingsHomeActionInterface,@"interface");
        Check(NMSettingsHomeItemAt(1,0).action==NMSettingsHomeActionDiagnostics,@"diagnostics");
        Check(NMSettingsHomeItemAt(2,0).action==NMSettingsHomeActionExport,@"export");
        Check(NMSettingsHomeItemAt(2,1).action==NMSettingsHomeActionImport,@"import");
        Check(NMSettingsHomeItemAt(2,2).action==NMSettingsHomeActionReset,@"reset");
        Check(NMSettingsHomeItemAt(2,3).action==NMSettingsHomeActionUndo,@"undo");
        Check(!NMSettingsHomeItemAt(-1,0) && !NMSettingsHomeItemAt(99,0) && !NMSettingsHomeItemAt(0,99),@"bounds");
        NSLog(@"Settings home tests passed");
    }
    return 0;
}
