#pragma once
#import <UIKit/UIKit.h>

// Main-thread, opt-in reconciler. It neither loads host views nor invokes
// private methods. Call after the legacy adapter releases its material.
// Existing didMoveToWindow callback; no-op when no mounts are active.
FOUNDATION_EXPORT void NMStrongGlassViewMoved(UIView *view);
FOUNDATION_EXPORT void NMStrongGlassHostAppeared(UIViewController *host);
FOUNDATION_EXPORT void NMStrongGlassRefresh(void);
FOUNDATION_EXPORT void NMStrongGlassPrepareLegacyRefresh(void);
FOUNDATION_EXPORT void NMStrongGlassReconcileWindow(UIWindow *window);
FOUNDATION_EXPORT NSDictionary *NMStrongGlassSnapshot(void);
