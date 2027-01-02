#pragma once
#import <UIKit/UIKit.h>
#ifdef __cplusplus
extern "C" {
#endif
void NMSlimLayout(UIView *view);
void NMSlimStart(void);
void NMSlimAppeared(void);
void NMSlimAttached(UIView *view);
#ifdef __cplusplus
}
#endif
@interface NMSlimController : UITableViewController
@end
