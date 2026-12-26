#import "NMPanelTheme.h"

@class NMVisualPreviewSelection;

// Select one exact class or deliberately opt into the former group behavior.
// A single eligible class uses the same confirmation without an extra page.
@interface NMVisualTargetViewController : NMPanelTableController
- (instancetype)initWithSelection:(NMVisualPreviewSelection *)selection;
+ (void)confirmOnPage:(UIViewController *)page
            selection:(NMVisualPreviewSelection *)selection
          targetClass:(NSString *)targetClass
           completion:(void (^)(BOOL started))completion;
@end
