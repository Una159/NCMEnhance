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

// Immutable choice presented to the user. Membership is bound to the
// confirmation records and review revision; geometry may legitimately change
// between opening the picker and returning to a music page.
@interface NMVisualPreviewSelection : NSObject
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *targets;
@property(nonatomic,readonly) NSUInteger generation;
- (instancetype)initWithIdentifier:(NSString *)identifier
                            review:(NSDictionary *)review
               verificationRecords:(NSDictionary *)records
                      observations:(NSArray<NSDictionary *> *)observations;
- (BOOL)isCurrentForReview:(NSDictionary *)review verificationRecords:(NSDictionary *)records;
// A nil class denotes the separate, explicit group action. A single target
// cannot accidentally expand into a group.
- (BOOL)offersClass:(NSString *)targetClass;
// Only the exact scope supplies a prior verdict. At capacity a new class
// may replace the oldest single-class record, with a separate warning.
- (NSDictionary *)previousRecordForClass:(NSString *)targetClass;
- (NSDictionary *)replacementForClass:(NSString *)targetClass;
@end

// Main-thread owner supplies monotonic times. This model never sees defaults,
// UIKit objects, user content, or an undo/backup store. A single live
// session and one bounded list of target records per effect exist in memory.
@interface NMVisualPreviewSession : NSObject
@property(nonatomic,readonly) NSUInteger generation;
@property(nonatomic,readonly) BOOL running;
@property(nonatomic,readonly) NMVisualEffects activeEffect;
@property(nonatomic,readonly) BOOL didMount;
@property(nonatomic,readonly) BOOL allTargetsMounted;
// Local UI only. Do not add this value to the general diagnostic projection.
@property(nonatomic,copy,readonly) NSString *targetClass;

- (BOOL)beginIdentifier:(NSString *)identifier
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now;
- (BOOL)beginIdentifier:(NSString *)identifier
            targetClass:(NSString *)targetClass
     expectedGeneration:(NSUInteger)generation
    verificationRecords:(NSDictionary *)records
                 uptime:(NSTimeInterval)now;
- (BOOL)includesClass:(NSString *)name;
- (BOOL)mustExpireAtUptime:(NSTimeInterval)now;
- (BOOL)endGeneration:(NSUInteger)generation
               reason:(NMVisualPreviewEnd)reason
               uptime:(NSTimeInterval)now;
- (void)observeRole:(NSString *)role
           decision:(NMVisualDecision)decision
          installed:(NMVisualEffects)installed;
- (void)observeClass:(NSString *)name role:(NSString *)role
            decision:(NMVisualDecision)decision installed:(NMVisualEffects)installed;
// A material may have mounted earlier and then been removed by the page.
- (void)recordInterruptionForEffects:(NMVisualEffects)effects;
- (void)recordInterruptionForClass:(NSString *)name effects:(NMVisualEffects)effects;
- (NSDictionary *)snapshotAtUptime:(NSTimeInterval)now;

// Completed tests never grant permission or enable switches. The generation
// protects the individual trial; the revision also protects against stale
// sheets from another window editing or erasing the same collection. The
// records key remains the newest result per effect. Use NMVisualReviewEntries
// for all targets, including older independent results of the same effect.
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

// Other classes keep restoration state, but cannot apply either the test
// effect or their saved effects until the isolated preview ends.
FOUNDATION_EXPORT NMVisualDecision NMVisualResolveForPreviewTarget(
    NSString *role, NSString *previousRole, BOOL attached, BOOL approved,
    NMVisualEffects saved, NMVisualEffects preview, BOOL targeted, double width, double height);

// Diagnostic projection only. It is not a preference source, a restore plan
// or evidence of a mounted effect. Always export the original saved values.
FOUNDATION_EXPORT NSDictionary<NSString *,NSNumber *> *NMEffectiveFeatureRequests(
    NSDictionary<NSString *,NSNumber *> *saved, NSDictionary *preview);

// No claim about on-screen visibility: evidence is scoped to one session.
FOUNDATION_EXPORT NSString *NMVisualPreviewResultText(NSDictionary *snapshot);
FOUNDATION_EXPORT NSString *NMVisualPreviewEndText(NSDictionary *snapshot);
