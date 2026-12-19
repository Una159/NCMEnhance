#import <UIKit/UIKit.h>
FOUNDATION_EXPORT void NMInterfaceHierarchyObserveView(UIView *view);
FOUNDATION_EXPORT NSDictionary *NMInterfaceHierarchySnapshot(void);
// Main-thread only. Weak samples previously collected by the opt-in observer.
FOUNDATION_EXPORT NSArray<UIView *> *NMInterfaceHierarchyLiveSamples(void);
