#import "NMCompatibilityReport.h"
#import "NMCompatibilityMatrix.h"
#import "NMSettingsContractAnalyzer.h"
#import "NMSelfCheck.h"
#import "NMHostLifecycleMonitor.h"

@interface NMCompatibilityReport ()
@property(nonatomic,assign,readwrite) NMCompatibilityGrade grade;
@property(nonatomic,copy,readwrite) NSString *summary;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *readyCapabilities;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *limitedCapabilities;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockingIssues;
@property(nonatomic,copy,readwrite) NSDictionary *details;
@end

@implementation NMCompatibilityReport
+ (instancetype)capture {
    NMCompatibilityReport *report=[NMCompatibilityReport new];
    NSMutableArray *ready=[NSMutableArray array];
    NSMutableArray *limited=[NSMutableArray array];
    NSMutableArray *blocking=[NSMutableArray array];

    for(NMCapability *capability in NMCompatibilityCapabilities()){
        if(capability.state==NMCapabilityStateVerified) {
            [ready addObject:capability.identifier];
        } else if(capability.state==NMCapabilityStateUnavailable) {
            // The legacy mutation gate remains strict. An unavailable
            // legacy Cell/Frame is a limitation, not evidence of a failed
            // RN inline placement or an unsafe entire plugin.
            BOOL legacyOnly=[capability.identifier isEqual:@"settings.arrowCell"] ||
                [capability.identifier isEqual:@"settings.frame"];
            NSMutableArray *bucket=legacyOnly ? limited : blocking;
            [bucket addObject:[NSString stringWithFormat:@"%@ unavailable%@",capability.identifier,
                legacyOnly ? @" (legacy native mutation only)" : @""]];
        } else {
            [limited addObject:[NSString stringWithFormat:@"%@ %@",capability.identifier,NMCapabilityStateTitle(capability.state)]];
        }
    }

    NSDictionary *contract=NMSettingsContractSnapshot();
    NSDictionary *contractSummary=contract[@"summary"] ?: @{};
    NSUInteger highRisk=[contractSummary[@"highRisk"] unsignedIntegerValue];
    NSUInteger insertion=[contractSummary[@"insertionCandidates"] unsignedIntegerValue];
    if(highRisk) [limited addObject:[NSString stringWithFormat:@"settings contracts high-risk=%lu",(unsigned long)highRisk]];
    if(!insertion) [limited addObject:@"native settings insertion contract not verified"];

    NSArray *checks=NMRunSelfChecks();
    NSDictionary *selfCheck=NMSelfCheckSummary(checks);
    // Only failed checks classified as failures are blocking; informational
    // misses and warnings are tracked separately in the summary.
    NSUInteger failures=[selfCheck[@"failures"] unsignedIntegerValue];
    NSUInteger warnings=[selfCheck[@"warnings"] unsignedIntegerValue];
    if(failures) [blocking addObject:[NSString stringWithFormat:@"self-check failures=%lu",(unsigned long)failures]];
    if(warnings) [limited addObject:[NSString stringWithFormat:@"self-check warnings=%lu",(unsigned long)warnings]];

    NSDictionary *lifecycle=NMHostLifecycleSummary();
    NSUInteger lifecycleCount=[lifecycle[@"total"] unsignedIntegerValue];
    if(!lifecycleCount) [limited addObject:@"no native settings lifecycle sample captured"];

    if(blocking.count) report.grade=NMCompatibilityGradeUnsafe;
    else if(limited.count) report.grade=NMCompatibilityGradePartial;
    else if(ready.count) report.grade=NMCompatibilityGradeReady;
    else report.grade=NMCompatibilityGradeUnknown;

    report.readyCapabilities=ready;
    report.limitedCapabilities=limited;
    report.blockingIssues=blocking;
    report.summary=[NSString stringWithFormat:@"%@ · ready=%lu limited=%lu blocking=%lu",
                    NMCompatibilityGradeTitle(report.grade),
                    (unsigned long)ready.count,
                    (unsigned long)limited.count,
                    (unsigned long)blocking.count];
    report.details=@{
        @"compatibility": NMCompatibilityMatrixSnapshot(),
        @"settingsContracts": contract,
        @"selfCheck": selfCheck,
        @"lifecycle": lifecycle
    };
    return report;
}
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"grade": NMCompatibilityGradeTitle(self.grade),
        @"summary": self.summary ?: @"",
        @"ready": self.readyCapabilities ?: @[],
        @"limited": self.limitedCapabilities ?: @[],
        @"blocking": self.blockingIssues ?: @[],
        @"details": self.details ?: @{}
    };
}
- (NSString *)textRepresentation {
    NSMutableString *text=[NSMutableString stringWithFormat:@"Compatibility: %@\n%@\n",
                           NMCompatibilityGradeTitle(self.grade),self.summary ?: @""];
    [text appendString:@"\nReady\n"];
    for(NSString *item in self.readyCapabilities) [text appendFormat:@"- %@\n",item];
    [text appendString:@"\nLimited\n"];
    for(NSString *item in self.limitedCapabilities) [text appendFormat:@"- %@\n",item];
    [text appendString:@"\nBlocking\n"];
    for(NSString *item in self.blockingIssues) [text appendFormat:@"- %@\n",item];
    return text;
}
@end

NSString *NMCompatibilityGradeTitle(NMCompatibilityGrade grade) {
    switch(grade) {
        case NMCompatibilityGradeReady: return @"Ready";
        case NMCompatibilityGradePartial: return @"Partial";
        case NMCompatibilityGradeUnsafe: return @"Unsafe";
        case NMCompatibilityGradeUnknown: return @"Unknown";
    }
    return @"Unknown";
}
