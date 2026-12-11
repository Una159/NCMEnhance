#import "NMRuntimeFingerprint.h"
#import "NMRuntimeIntrospection.h"
#import "NMSettingsModelResolver.h"
#import "NMSettingsSectionContract.h"

@interface NMRuntimeFingerprint ()
@property(nonatomic,copy,readwrite) NSString *bundleIdentifier;
@property(nonatomic,copy,readwrite) NSString *appVersion;
@property(nonatomic,copy,readwrite) NSString *buildVersion;
@property(nonatomic,copy,readwrite) NSString *settingsControllerClass;
@property(nonatomic,copy,readwrite) NSString *settingsCellClass;
@property(nonatomic,copy,readwrite) NSString *settingsFrameClass;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *modelClasses;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *sectionSelectors;
@property(nonatomic,copy,readwrite) NSString *identifier;
@property(nonatomic,assign,readwrite) BOOL complete;
@end
@implementation NMRuntimeFingerprint
- (NSDictionary *)dictionaryRepresentation {
 return @{@"bundleIdentifier":self.bundleIdentifier?:@"",@"appVersion":self.appVersion?:@"",
 @"buildVersion":self.buildVersion?:@"",@"settingsControllerClass":self.settingsControllerClass?:@"",
 @"settingsCellClass":self.settingsCellClass?:@"",@"settingsFrameClass":self.settingsFrameClass?:@"",
 @"modelClasses":self.modelClasses?:@[],@"sectionSelectors":self.sectionSelectors?:@[],
 @"identifier":self.identifier?:@"",@"complete":@(self.complete)};
}
@end
static NSString *NMResolved(NSArray<NSString *> *names){
 for(NSString *name in names){Class cls=NSClassFromString(name);if(cls)return NSStringFromClass(cls);}
 return @"";
}
static NSString *NMStableHash(NSString *value){
 const char *bytes=value.UTF8String?:""; uint64_t hash=1469598103934665603ULL;
 while(*bytes){hash^=(unsigned char)*bytes++;hash*=1099511628211ULL;}
 return [NSString stringWithFormat:@"%016llx",(unsigned long long)hash];
}
NMRuntimeFingerprint *NMCaptureRuntimeFingerprint(void){
 NMRuntimeFingerprint *fp=[NMRuntimeFingerprint new]; NSDictionary *info=NSBundle.mainBundle.infoDictionary?:@{};
 fp.bundleIdentifier=NSBundle.mainBundle.bundleIdentifier?:@"";
 fp.appVersion=[info[@"CFBundleShortVersionString"] description]?:@"";
 fp.buildVersion=[info[@"CFBundleVersion"] description]?:@"";
 fp.settingsControllerClass=NMResolved(NMRuntimeClassCandidatesForSettings());
 fp.settingsCellClass=NMResolved(NMRuntimeClassCandidatesForSettingsCell());
 fp.settingsFrameClass=NMResolved(NMRuntimeClassCandidatesForSettingsFrame());
 NMSettingsModelResolution *models=NMResolveSettingsModels(); fp.modelClasses=models.availableClasses?:@[];
 NMSettingsSectionContract *section=NMResolveSettingsSectionContract(); fp.sectionSelectors=section.readSelectors?:@[];
 NSArray *parts=@[fp.bundleIdentifier,fp.appVersion,fp.buildVersion,fp.settingsControllerClass,fp.settingsCellClass,
 fp.settingsFrameClass,[fp.modelClasses componentsJoinedByString:@","],[fp.sectionSelectors componentsJoinedByString:@","]];
 fp.identifier=NMStableHash([parts componentsJoinedByString:@"|"]);
 fp.complete=fp.bundleIdentifier.length&&fp.appVersion.length&&fp.settingsControllerClass.length&&fp.settingsCellClass.length;
 return fp;
}
NSString *NMRuntimeFingerprintIdentifier(void){return NMCaptureRuntimeFingerprint().identifier?:@"";}
