#pragma once
#import "NMVisualSession.h"

FOUNDATION_EXPORT const NSTimeInterval NMVisualPreviewDuration;

typedef NS_ENUM(NSUInteger, NMVisualPreviewEnd) {
    NMVisualPreviewEndManual,
    NMVisualPreviewEndTimeout,
    NMVisualPreviewEndBackground,
    NMVisualPreviewEndSettings,
    NMVisualPreviewEndVerification,
};

// Main-thread owner supplies monotonic times. This model never sees defaults,
// UIKit objects, user content, or an undo/backup store. A single live
// session and at most one completed record per effect exist in memory.
@interface NMVisualPreviewSession : NSObject
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly) BOOL running;
@property(nonatomic,readonly) NMVisualEffects activeEffect;
@property(nonatomic,readonly) BOOL didMount;

- (BOOL)beginIdentifier:(NSString *)identifier
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now;
- (BOOL)mustExpireAtUptime:(NSTimeInterval)now;
- (BOOL)endGeneration:(NSUInteger)generation
               reason:(NMVisualPreviewEnd)reason
               uptime:(NSTimeInterval)now;
- (void)observeRole:(NSString *)role
           decision:(NMVisualDecision)decision
          installed:(NMVisualEffects)installed;
// A material may have mounted earlier and then been removed by the page.
- (void)recordInterruptionForEffects:(NMVisualEffects)effects;
- (NSDictionary *)snapshotAtUptime:(NSTimeInterval)now;

// Completed tests never grant permission or enable switches. The generation
// protects the individual trial; the revision also protects against stale
// sheets from another window editing or erasing the same collection.
- (NSDictionary *)reviewSnapshot;
- (BOOL)recordFinding:(NSString *)finding
        forIdentifier:(NSString *)identifier
           generation:(NSUInteger)generation
             revision:(NSUInteger)revision;
- (BOOL)clearReviewsAtRevision:(NSUInteger)revision;
@end

// Keep the union registered while the preview is active, but apply only its
// single bit. A paused, saved effect must not occupy a bounded standby slot:
// restoring it must remain possible even if many other views were attached.
FOUNDATION_EXPORT NMVisualDecision NMVisualResolveWithPreview(
    NSString *role, NSString *previousRole, BOOL attached, BOOL approved,
    NMVisualEffects saved, NMVisualEffects preview, double width, double height);

// Diagnostic projection only. It is not a preference source, a restore plan
// or evidence of a mounted effect. Always export the original saved values.
FOUNDATION_EXPORT NSDictionary<NSString *,NSNumber *> *NMEffectiveFeatureRequests(
    NSDictionary<NSString *,NSNumber *> *saved, NSDictionary *preview);

// No claim about on-screen visibility: evidence is scoped to one session.
FOUNDATION_EXPORT NSString *NMVisualPreviewResultText(NSDictionary *snapshot);
FOUNDATION_EXPORT NSString *NMVisualPreviewEndText(NSDictionary *snapshot);
