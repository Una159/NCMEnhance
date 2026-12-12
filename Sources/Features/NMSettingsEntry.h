#import <UIKit/UIKit.h>
#ifdef __cplusplus
extern "C" {
#endif
void NMSettingsEntryAttach(UIViewController *host);
void NMSettingsEntryOpen(UIViewController *host);
void NMSettingsEntryDetachFallback(UIViewController *host);
#ifdef __cplusplus
}
#endif
