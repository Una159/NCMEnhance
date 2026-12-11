#import "NMDiagnosticSnapshot.h"
#import "NMCompatibility.h"
#import "NMCompatibilityMatrix.h"
#import "NMFeatureRegistry.h"
#import "NMRuntimeIntrospection.h"
#import "NMEventStore.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

static NSString *NMDeviceMachine(void) {
    struct utsname systemInfo;
    if (uname(&systemInfo) != 0) return @"unknown";
    return [NSString stringWithUTF8String:systemInfo.machine] ?: @"unknown";
}

static NSArray<NSString *> *NMObservedClassNames(void) {
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSetWithArray:@[
        @"NMLaunchAdSubBaseView",
        @"SettingArrowCellModel",
        @"SettingSwitchCellModel",
        @"SettingCellModel",
        @"NMTabBarController",
        @"NMMainViewController",
        @"NMAppDelegate"
    ]];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettings()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsCell()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsFrame()];
    return names.array;
}

static NSString *NMClassStateLabel(NSString *name) {
    Class cls = NSClassFromString(name);
    if (!cls) return @"unavailable";
    NMCompatibilityState state = NMCompatibilityStateForClass(name);
    return state == NMCompatibilityStateVerified ? @"verified" : @"observed";
}

@interface NMDiagnosticSnapshot ()
@property(nonatomic,copy,readwrite) NSString *bundleIdentifier;
@property(nonatomic,copy,readwrite) NSString *appVersion;
@property(nonatomic,copy,readwrite) NSString *buildVersion;
@property(nonatomic,copy,readwrite) NSString *systemVersion;
@property(nonatomic,copy,readwrite) NSString *deviceModel;
@property(nonatomic,copy,readwrite) NSDate *capturedAt;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSString *> *classStates;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *featureStates;
@end

@implementation NMDiagnosticSnapshot
+ (instancetype)capture {
    NMDiagnosticSnapshot *snapshot = [NMDiagnosticSnapshot new];
    NSBundle *bundle = NSBundle.mainBundle;
    NSDictionary *info = bundle.infoDictionary ?: @{};
    snapshot.bundleIdentifier = bundle.bundleIdentifier ?: @"unknown";
    snapshot.appVersion = [info[@"CFBundleShortVersionString"] description] ?: @"unknown";
    snapshot.buildVersion = [info[@"CFBundleVersion"] description] ?: @"unknown";
    snapshot.systemVersion = UIDevice.currentDevice.systemVersion ?: @"unknown";
    snapshot.deviceModel = NMDeviceMachine();
    snapshot.capturedAt = [NSDate date];

    NSMutableDictionary *classStates = [NSMutableDictionary dictionary];
    for (NSString *name in NMObservedClassNames()) classStates[name] = NMClassStateLabel(name);
    snapshot.classStates = classStates;

    NSMutableDictionary *featureStates = [NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        featureStates[feature.identifier] = @(NMFeatureIsEnabled(feature));
    }
    snapshot.featureStates = featureStates;
    return snapshot;
}

- (NSDictionary *)dictionaryRepresentation {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ssZZZZZ";

    NSMutableArray *events = [NSMutableArray array];
    for (NMEvent *event in NMEventRecent(100)) [events addObject:[event dictionaryRepresentation]];

    return @{
        @"schema": @2,
        @"capturedAt": [formatter stringFromDate:self.capturedAt ?: [NSDate date]],
        @"host": @{
            @"bundleIdentifier": self.bundleIdentifier ?: @"unknown",
            @"version": self.appVersion ?: @"unknown",
            @"build": self.buildVersion ?: @"unknown"
        },
        @"device": @{
            @"systemVersion": self.systemVersion ?: @"unknown",
            @"machine": self.deviceModel ?: @"unknown"
        },
        @"classes": self.classStates ?: @{},
        @"features": self.featureStates ?: @{},
        @"compatibility": NMCompatibilityMatrixSnapshot(),
        @"settingsRuntime": NMRuntimeSettingsCapabilitySnapshot(),
        @"events": @{
            @"statistics": NMEventStatistics(),
            @"recent": events
        }
    };
}

- (NSData *)JSONData:(NSError **)error {
    return [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation]
                                           options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                             error:error];
}

- (NSString *)textReport {
    NSMutableString *text = [NSMutableString string];
    [text appendString:@"NCMEnhance Diagnostic Report\n"];
    [text appendString:@"===========================\n"];
    [text appendFormat:@"Bundle: %@\n", self.bundleIdentifier];
    [text appendFormat:@"App: %@ (%@)\n", self.appVersion, self.buildVersion];
    [text appendFormat:@"iOS: %@\n", self.systemVersion];
    [text appendFormat:@"Device: %@\n\n", self.deviceModel];

    [text appendString:@"Runtime classes\n"];
    for (NSString *name in [[self.classStates allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        [text appendFormat:@"- %@: %@\n", name, self.classStates[name]];
    }

    [text appendString:@"\nFeatures\n"];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        [text appendFormat:@"- %@: %@ / %@\n",
         feature.identifier,
         NMFeatureIsEnabled(feature) ? @"enabled" : @"disabled",
         NMFeatureAvailabilityTitle(feature.availability)];
    }

    [text appendString:@"\nCompatibility\n"];
    for (NMCapability *capability in NMCompatibilityCapabilities()) {
        [text appendFormat:@"- %@: %@\n", capability.identifier, NMCapabilityStateTitle(capability.state)];
    }

    NSDictionary *stats = NMEventStatistics();
    [text appendString:@"\nEvents\n"];
    [text appendFormat:@"- total: %@\n", stats[@"total"]];
    [text appendFormat:@"- warning: %@\n", stats[@"warning"]];
    [text appendFormat:@"- error: %@\n", stats[@"error"]];
    for (NMEvent *event in NMEventRecent(30)) {
        [text appendFormat:@"- [%@] %@\n", event.category, event.message];
    }
    return text;
}
@end

NSString *NMDiagnosticLogPath(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
}

NSString *NMDiagnosticExportDirectory(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-Exports"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return directory;
}

static NSString *NMDiagnosticTimestamp(void) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    return [formatter stringFromDate:[NSDate date]];
}

NSString *NMDiagnosticWriteSnapshot(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot = [NMDiagnosticSnapshot capture];
    NSData *data = [snapshot JSONData:error];
    if (!data) return nil;
    NSString *filename = [NSString stringWithFormat:@"NCMEnhance-%@.json", NMDiagnosticTimestamp()];
    NSString *path = [NMDiagnosticExportDirectory() stringByAppendingPathComponent:filename];
    if (![data writeToFile:path options:NSDataWritingAtomic error:error]) return nil;
    return path;
}

NSString *NMDiagnosticWriteCombinedReport(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot = [NMDiagnosticSnapshot capture];
    NSMutableString *report = [[snapshot textReport] mutableCopy];
    NSString *log = [NSString stringWithContentsOfFile:NMDiagnosticLogPath()
                                              encoding:NSUTF8StringEncoding
                                                 error:nil];
    if (log.length > 0) {
        [report appendString:@"\nRuntime log\n-----------\n"];
        [report appendString:log];
    }
    NSString *filename = [NSString stringWithFormat:@"NCMEnhance-%@.txt", NMDiagnosticTimestamp()];
    NSString *path = [NMDiagnosticExportDirectory() stringByAppendingPathComponent:filename];
    if (![report writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error]) return nil;
    return path;
}
