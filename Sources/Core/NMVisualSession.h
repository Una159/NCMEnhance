#pragma once
#import "NMVisualPolicy.h"

// These are the containers, not the song cells or background decorations
// inside them. A class match still needs live layout and ownership checks.
static inline NSString *NMHostContainerRole(NSString *name) {
    if ([name isEqual:@"NMTabBarPlayingMediaView"] ||
        [name isEqual:@"NMTabBarPlayingMediaFloatingView"]) return @"playbar";
    if ([name isEqual:@"NMHomeTabbarView"] || [name isEqual:@"NMTabBar"] ||
        [name isEqual:@"UITabBar"]) return @"tab";
    if ([name isEqual:@"NMPlayView"]) return @"player";
    return nil;
}

// Observation, verification and the adapter share this exact classifier.
// A role is a hint, never a grant. "table" alone is not evidence for a tab bar.
static inline NSString *NMVisualRoleForClassName(NSString *name) {
    if (![name isKindOfClass:NSString.class]) return nil;
    NSString *container=NMHostContainerRole(name);
    if (container) return container;
    // The media stack shares the navigation prefix. Its children, artwork
    // and background must never be offered as independent bottom bars.
    if ([name hasPrefix:@"NMTabBarPlaying"] || [name hasPrefix:@"NMTabBarMedia"] ||
        [name hasPrefix:@"_NMTabBarMedia"] || [name isEqual:@"_UIBottomTabBarGroupView"] ||
        [name containsString:@"_UITabBarPlatterView"] || [name containsString:@"_UITabBarItemPlatterView"] ||
        [name hasPrefix:@"NMHomeTabbarItem"] || [name isEqual:@"NMFlatTabBarHostView"]) return nil;
    NSString *value=name.lowercaseString;
    if ([value containsString:@"tabbar"]) return @"tab";
    if ([value containsString:@"navigation"]) return @"navigation";
    if ([value containsString:@"search"]) return @"search";
    if ([value containsString:@"playbar"]) return @"playbar";
    if ([value containsString:@"player"]) return @"player";
    if ([value containsString:@"playback"]) return @"playback";
    return nil;
}

// Only the first sighting of a class consumes a slot. At capacity the same
// class must still be able to reach two instances and become reviewable.
// The caller serializes writes and handles pointer identity and role checks.
static inline BOOL NMVisualRecordObservation(NSMutableDictionary<NSString *,NSNumber *> *counts,
                                             NSMutableArray<NSString *> *order,
                                             NSString *name, NSUInteger limit) {
    NSNumber *previous=counts[name];
    if (!previous) {
        if (counts.count>=limit) return NO;
        [order addObject:name];
    }
    counts[name]=@(previous.unsignedIntegerValue+1);
    return YES;
}

static inline NSString *NMVisualRecordKey(NSString *name, NSString *role) {
    return [NSString stringWithFormat:@"%@|%@",role ?: @"unknown",name ?: @"unknown"];
}

// A saved decision (including a refusal made when an older version put
// media bars under "tab") takes precedence over live recognition. Never
// migrate a class approval to another role implicitly.
static inline BOOL NMHostContainerCanMatch(NSDictionary *records, NSString *name, NSString *role) {
    if (![NMHostContainerRole(name) isEqual:role]) return NO;
    if (records[NMVisualRecordKey(name,role)]) return NO;
    if ([role isEqual:@"playbar"] && records[NMVisualRecordKey(name,@"tab")]) return NO;
    return YES;
}

// Build an exact name -> role index. Never count a stale record for another
// role, an invalid approval value, or an entry under a different storage key.
static inline NSDictionary<NSString *,NSString *> *NMVisualApprovedRoles(NSDictionary *records) {
    if (![records isKindOfClass:NSDictionary.class]) return @{};
    NSMutableDictionary *roles=[NSMutableDictionary dictionary];
    for (id key in records) {
        id entry=records[key];
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *name=entry[@"class"];
        NSString *role=NMVisualRoleForClassName(name);
        if (!role || ![key isEqual:NMVisualRecordKey(name,role)]) continue;
        if (NMVisualApprovalMatches(entry,name,role)) roles[name]=role;
    }
    return [roles copy];
}

typedef NS_ENUM(NSUInteger, NMVisualDisposition) {
    NMVisualForget,       // detached, revoked, unknown or changed identity
    NMVisualStandby,      // approved, no effect requested: weak reference only
    NMVisualTrack         // requested, including views still awaiting layout
};

typedef struct {
    NMVisualDisposition disposition;
    NMVisualEffects effects;
} NMVisualDecision;

static inline NMVisualDecision NMVisualResolve(NSString *role, NSString *previousRole,
                                              BOOL attached, BOOL approved,
                                              NMVisualEffects requested,
                                              double width, double height) {
    NMVisualEffects scope=NMVisualScope(role);
    if (!attached || !approved || !scope || (previousRole && ![previousRole isEqualToString:role]))
        return (NMVisualDecision){NMVisualForget,NMVisualNone};
    if (!(requested & scope))
        return (NMVisualDecision){NMVisualStandby,NMVisualNone};
    return (NMVisualDecision){NMVisualTrack,NMVisualPlan(role,requested,YES,width,height)};
}

// A host replacing an installed layer value or removing our material is an
// ownership change, not a request to write the value back every layout pass.
// Keep this per instance AND per bit, never in preferences. Geometry deferral
// and a preview temporarily masking a saved choice must not rearm the bit.
typedef struct {
    NMVisualEffects paused;
    NMVisualEffects newlyPaused;
    NMVisualEffects applicable;
} NMVisualOwnership;

static inline NMVisualOwnership NMVisualResolveOwnership(
    NMVisualEffects requested, NMVisualEffects planned, NMVisualEffects previous,
    NMVisualEffects stillInstalled, NMVisualEffects alreadyPaused) {
    NMVisualEffects lost=previous & ~stillInstalled & requested;
    NMVisualEffects paused=(alreadyPaused | lost) & requested;
    return (NMVisualOwnership){paused,lost & ~alreadyPaused,planned & requested & ~paused};
}

// Both indices live on the main thread. Pointer identity matters: two distinct
// views may compare equal. Neither table owns a view or any of its children.
// The limit applies to standby/observation only, never to reversible effects.
static inline NSHashTable *NMVisualWeakIndex(void) {
    return [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory |
                                            NSPointerFunctionsObjectPointerPersonality];
}

static inline BOOL NMVisualRemember(NSHashTable *index, id object, NSUInteger limit) {
    if (!index || !object) return NO;
    if ([index containsObject:object]) return YES;
    if (index.count>=limit && index.allObjects.count>=limit) return NO;
    [index addObject:object];
    return YES;
}

// The active set is deliberately uncapped: capacity pressure may defer
// re-activation, but can never lose an outstanding restoration.
static inline BOOL NMVisualPlace(NSHashTable *active, NSHashTable *standby, id view,
                                 NMVisualDisposition disposition, NSUInteger limit) {
    if (!view) return NO;
    if (disposition==NMVisualTrack) {
        if (!active) return NO;
        [standby removeObject:view];
        [active addObject:view];
        return YES;
    }
    [active removeObject:view];
    if (disposition==NMVisualStandby) return NMVisualRemember(standby,view,limit);
    [standby removeObject:view];
    return YES;
}

// A strong snapshot lasts only for this pass. Moving between weak sets while
// applying an edit cannot double-apply the same object or skip its neighbor.
static inline NSArray *NMVisualRefreshOrder(NSHashTable *active, NSHashTable *standby,
                                           NSArray *approvedSamples) {
    NSMutableArray *order=[NSMutableArray arrayWithArray:active.allObjects ?: @[]];
    [order addObjectsFromArray:standby.allObjects ?: @[]];
    for (id view in approvedSamples) {
        if ([order indexOfObjectIdenticalTo:view]==NSNotFound) [order addObject:view];
    }
    return [order copy];
}
