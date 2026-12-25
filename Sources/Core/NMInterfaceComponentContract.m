#import "NMInterfaceComponentContract.h"
#import "../Features/NMInterfaceHierarchyObserver.h"
#import "NMInterfaceVerificationStore.h"
#import "NMVisualSession.h"
#import "NMFeatureStatus.h"
#import <UIKit/UIKit.h>

// Build both lists from one immutable snapshot. Diagnostics may read it in
// the background; no live view enumeration, KVC or preference reads per row.
static NSDictionary *NMBuildComponentContract(NSDictionary *evidence, NSDictionary *records) {
    NSDictionary *counts=evidence[@"counts"];
    NSMutableArray *candidates=[NSMutableArray array];
    NSMutableArray *stable=[NSMutableArray array];
    NSMutableDictionary *roles=[NSMutableDictionary dictionary];
    for (NSString *name in evidence[@"samples"]) {
        NSString *role=NMVisualRoleForClassName(name);
        if (!role) continue;
        Class cls=NSClassFromString(name);
        if (!cls) continue;
        BOOL view=[cls isSubclassOfClass:UIView.class];
        NSUInteger seen=[counts[name] unsignedIntegerValue];
        BOOL ready=view && seen>=2;
        BOOL verified=ready && NMVisualApprovalMatches(records[NMVisualRecordKey(name,role)],name,role);
        NSDictionary *row=@{@"class":name,@"role":role,@"loaded":@YES,@"uiView":@(view),
                            @"observations":@(seen),@"stableCandidate":@(ready),
                            @"safeToObserve":@(view),@"safeToModify":@(verified)};
        [candidates addObject:row];
        if (ready) [stable addObject:row];
        if (!roles[role]) roles[role]=[NSMutableArray array];
        [roles[role] addObject:name];
    }
    return @{@"state":stable.count ? @"candidate-ready" : (candidates.count ? @"observed" : @"waiting"),
             @"roles":[[NSDictionary alloc] initWithDictionary:roles copyItems:YES],
             @"candidates":[candidates copy],@"stableCandidates":[stable copy],
             @"revision":evidence[@"revision"],@"generation":evidence[@"generation"],
             @"classLimit":evidence[@"classLimit"],@"limitReached":evidence[@"limitReached"],
             @"modificationGate":@"explicit device verification required"};
}

NSDictionary *NMInterfaceComponentContractSnapshot(void) {
    return NMBuildComponentContract(NMInterfaceHierarchySnapshot(),NMInterfaceVerificationSnapshot());
}

NSArray<NSDictionary *> *NMInterfaceStableCandidates(void) {
    return NMInterfaceComponentContractSnapshot()[@"stableCandidates"];
}

NSDictionary *NMInterfaceComponentReviewSnapshot(NSString *effectIdentifier) {
    NSDictionary *evidence=NMInterfaceHierarchySnapshot();
    NSDictionary *records=NMInterfaceVerificationSnapshot();
    NSDictionary *contract=NMBuildComponentContract(evidence,records);
    NSDictionary *groups=NMVisualReviewGroupsForFeature(contract[@"candidates"],records,effectIdentifier);
    // A home bar is normally a singleton. Offer it only while its exact
    // instance is on screen. Keep this out of the generic stable-candidate
    // API and do not invent a second observation or write a preference.
    BOOL tabScope=!effectIdentifier || (NMVisualFeatureBits()[effectIdentifier].unsignedIntegerValue & NMVisualScope(@"tab"));
    NSNumber *ticket=tabScope ? NMHomeTabBarTicket() : nil;
    NSString *home=@"NMHomeTabbarView";
    NSDictionary *previous=records[NMVisualRecordKey(home,@"tab")];
    NSNumber *seen=evidence[@"counts"][home] ?: @0;
    NSDictionary *direct=nil;
    BOOL explicitlyRejected=NMVisualDenialMatches(previous,home,@"tab") &&
                            !NMVisualReviewIsPending(previous,home,@"tab");
    if (ticket && seen.unsignedIntegerValue<2 && !explicitlyRejected && !NMVisualApprovalMatches(previous,home,@"tab")) {
        direct=@{@"class":home,@"role":@"tab",@"observations":seen,@"approved":@NO,
                 @"rejected":@NO,@"reviewPending":@(NMVisualReviewIsPending(previous,home,@"tab")),@"homeTicket":ticket};
        NSMutableArray *pending=[groups[@"pending"] mutableCopy];
        [pending insertObject:direct atIndex:0];
        NSMutableArray *collecting=[NSMutableArray array];
        for (NSDictionary *row in groups[@"collecting"])
            if (![row[@"class"] isEqual:home]) [collecting addObject:row];
        groups=@{@"approved":groups[@"approved"],@"pending":[pending copy],@"collecting":[collecting copy],@"rejected":groups[@"rejected"]};
    }
    return @{@"groups":groups,@"records":records,@"count":@([evidence[@"samples"] count]),
             @"homeCandidate":direct ?: @{},
             @"revision":evidence[@"revision"],@"generation":evidence[@"generation"],
             @"classLimit":evidence[@"classLimit"],@"limitReached":evidence[@"limitReached"]};
}

BOOL NMInterfaceCommitReviewDecision(NSDictionary *row, NSDictionary *expectedRecord,
                                     NSUInteger generation, BOOL approve) {
    if (!NSThread.isMainThread || ![row isKindOfClass:NSDictionary.class]) return NO;
    NSString *name=row[@"class"], *role=NMVisualRoleForClassName(name);
    if (!role || ![role isEqual:row[@"role"]]) return NO;
    NSDictionary *current=NMInterfaceVerificationSnapshot()[NMVisualRecordKey(name,role)];
    // Comparing the whole saved entry also catches a revoke/approve cycle
    // that ended at the same boolean while an action sheet was presented.
    if (current!=expectedRecord && ![current isEqual:expectedRecord]) return NO;
    BOOL wasApproved=NMVisualApprovalMatches(current,name,role);
    if (![row[@"approved"] isEqual:@(wasApproved)]) return NO;
    if (NMVisualDenialMatches(current,name,role) && !NMVisualReviewIsPending(current,name,role)) return NO;
    if (wasApproved) {
        if (approve) return NO;
    } else if (row[@"homeTicket"]) {
        if (![name isEqual:@"NMHomeTabbarView"] || ![role isEqual:@"tab"] ||
            ![row[@"homeTicket"] isKindOfClass:NSNumber.class] ||
            ![row[@"homeTicket"] isEqual:NMHomeTabBarTicket()] ||
            [NMInterfaceHierarchySnapshot()[@"generation"] unsignedIntegerValue]!=generation) return NO;
    } else {
        NSNumber *shown=row[@"observations"];
        if (![shown isKindOfClass:NSNumber.class] || shown.integerValue<2) return NO;
        NSDictionary *evidence=NMInterfaceHierarchySnapshot();
        if ([evidence[@"generation"] unsignedIntegerValue]!=generation ||
            [evidence[@"counts"][name] unsignedIntegerValue]<2 ||
            ![NSClassFromString(name) isSubclassOfClass:UIView.class]) return NO;
    }
    NMInterfaceVerificationRecord(name,role,approve,
        approve ? (row[@"homeTicket"] ? @"confirmed live home bar" : @"approved from on-device candidate inspector") :
        (wasApproved ? @"revoked from on-device candidate inspector" : @"rejected from on-device candidate inspector"));
    return YES;
}

BOOL NMInterfaceRestoreRejectedReview(NSDictionary *row, NSDictionary *expectedRecord) {
    if (!NSThread.isMainThread || ![row isKindOfClass:NSDictionary.class] ||
        ![row[@"rejected"] isEqual:@YES] || ![row[@"approved"] isEqual:@NO]) return NO;
    NSString *name=row[@"class"], *role=NMVisualRoleForClassName(name);
    if (!role || ![role isEqual:row[@"role"]]) return NO;
    return NMInterfaceVerificationReconsider(name,role,expectedRecord);
}
