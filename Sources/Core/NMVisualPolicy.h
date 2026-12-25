#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

// Shared by the registry, the visual adapter and the standalone Foundation
// tests. Only the four bar-specific IDs replace the two former paired IDs.
#define NMTabGlassID       @"interface.tab_glass"
#define NMPlaybarGlassID   @"interface.playbar_glass"
#define NMTabShadowID      @"interface.tab_shadow"
#define NMPlaybarShadowID  @"interface.playbar_shadow"

typedef NS_OPTIONS(NSUInteger, NMVisualEffects) {
    NMVisualNone           = 0,
    NMVisualCorners        = 1u << 0,
    NMVisualTabGlass       = 1u << 1,
    NMVisualPlaybarGlass   = 1u << 2,
    NMVisualTabShadow      = 1u << 3,
    NMVisualPlaybarShadow  = 1u << 4,
    NMVisualSoftening      = 1u << 5,
    NMVisualGlassMask      = NMVisualTabGlass | NMVisualPlaybarGlass,
    NMVisualShadowMask     = NMVisualTabShadow | NMVisualPlaybarShadow,
};

static inline NMVisualEffects NMVisualScope(NSString *role) {
    if ([role isEqualToString:@"tab"])
        return NMVisualCorners | NMVisualTabGlass | NMVisualTabShadow;
    if ([role isEqualToString:@"playbar"])
        return NMVisualCorners | NMVisualPlaybarGlass | NMVisualPlaybarShadow;
    if ([role isEqualToString:@"player"] || [role isEqualToString:@"playback"])
        return NMVisualCorners | NMVisualSoftening;
    if ([role isEqualToString:@"search"] || [role isEqualToString:@"navigation"])
        return NMVisualCorners;
    return NMVisualNone;
}

// Invalid or stale metadata cannot grant approval to a different component.
static inline BOOL NMVisualApprovalMatches(id record, NSString *name, NSString *role) {
    if (![record isKindOfClass:NSDictionary.class] || !name.length || !role.length) return NO;
    NSDictionary *entry=record;
    NSNumber *approved=entry[@"approved"];
    return [entry[@"class"] isEqual:name] && [entry[@"role"] isEqual:role] &&
           [approved isKindOfClass:NSNumber.class] && [approved isEqualToNumber:@YES];
}

// Reconsideration is persisted as a denied record until a fresh explicit
// confirmation. It must never become permission through automatic discovery.
static inline BOOL NMVisualDenialMatches(id record, NSString *name, NSString *role) {
    if (![record isKindOfClass:NSDictionary.class] || !name.length || !role.length) return NO;
    NSDictionary *entry=record;
    return [entry[@"class"] isEqual:name] && [entry[@"role"] isEqual:role] &&
           [entry[@"approved"] isKindOfClass:NSNumber.class] && [entry[@"approved"] isEqualToNumber:@NO];
}
static inline BOOL NMVisualReviewIsPending(id record, NSString *name, NSString *role) {
    return NMVisualDenialMatches(record,name,role) && [record[@"reviewPending"] isEqual:@YES];
}

// Require a verified class or an eligible, explicitly requested host instance.
// An attached view can initially have zero size: wait for valid geometry.
static inline NMVisualEffects NMVisualPlan(NSString *role, NMVisualEffects requested,
                                            BOOL approved, double width, double height) {
    if (!approved || !isfinite(width) || !isfinite(height) || width<=0 || height<=0)
        return NMVisualNone;
    NMVisualEffects effects=requested & NMVisualScope(role);
    if (width<120 || height<36) effects &= ~NMVisualGlassMask;
    if (width<220 || height<140) effects &= ~NMVisualSoftening;
    return effects;
}

// Expand only when both successors exist. An explicit split value, including
// false, always wins. Callers validate the entire input before expansion.
static inline NSDictionary<NSString *,NSNumber *> *NMExpandedVisualSettings(
    NSDictionary<NSString *,NSNumber *> *values, NSSet<NSString *> *known) {
    if (!values[@"interface.glass_surface"] && !values[@"interface.floating_shadow"]) return values;
    NSDictionary *pairs=@{@"interface.glass_surface":@[NMTabGlassID,NMPlaybarGlassID],
                          @"interface.floating_shadow":@[NMTabShadowID,NMPlaybarShadowID]};
    NSMutableDictionary *expanded=[values mutableCopy];
    for (NSString *legacy in pairs) {
        NSNumber *value=values[legacy];
        NSArray *keys=pairs[legacy];
        if (!value || [known containsObject:legacy] ||
            ![known containsObject:keys[0]] || ![known containsObject:keys[1]]) continue;
        for (NSString *key in keys) if (!values[key]) expanded[key]=value;
        [expanded removeObjectForKey:legacy];
    }
    return [expanded copy];
}
