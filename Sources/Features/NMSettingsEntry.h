#import <UIKit/UIKit.h>
#ifdef __cplusplus
extern "C" {
#endif
void NMSettingsEntryAttach(UIViewController *host);
void NMSettingsEntryOpen(UIViewController *host);
void NMSettingsEntryDetachFallback(UIViewController *host);
BOOL NMSettingsIsTabHost(UIViewController *host);
void NMSettingsInlineAttach(UIViewController *host);
void NMSettingsInlineScheduleLayout(UIViewController *host);
#ifdef __cplusplus
}
#endif
