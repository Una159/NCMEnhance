#import "NMPanelTheme.h"
#import "../Core/NMPanelThemePolicy.h"
#import <ImageIO/ImageIO.h>
#import "../Features/NMInterfaceHierarchyObserver.h"

static NSString *const NMThemeKey=@"NCMEnhance.panelTheme.v1";
static dispatch_queue_t NMThemeIOQueue(void) {
    static dispatch_queue_t queue; static dispatch_once_t once;
    dispatch_once(&once, ^{ queue=dispatch_queue_create("com.ncmenhance.panel.theme",DISPATCH_QUEUE_SERIAL); });
    return queue;
}
static NSURL *NMThemeFolder(void) {
    NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [[base URLByAppendingPathComponent:@"NCMEnhance" isDirectory:YES] URLByAppendingPathComponent:@"PanelTheme" isDirectory:YES];
}
static NSURL *NMThemeURL(NSString *name) {
    return NMPanelThemeAssetNameValid(name) ? [NMThemeFolder() URLByAppendingPathComponent:name] : nil;
}
static NSCache<NSString *,UIImage *> *NMThemeCache(void) {
    static NSCache *cache; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache=[NSCache new]; cache.countLimit=2; cache.totalCostLimit=24*1024*1024; });
    return cache;
}
NSDictionary *NMPanelThemeSaved(void) {
    return NMPanelThemeNormalize([NSUserDefaults.standardUserDefaults dictionaryForKey:NMThemeKey]);
}
static NSArray *NMThemeAssets(NSDictionary *theme) {
    NSMutableArray *names=[NSMutableArray array];
    for (NSString *key in @[@"shared",@"light",@"dark"]) if (NMPanelThemeAssetNameValid(theme[key])) [names addObject:theme[key]];
    return names;
}
BOOL NMPanelThemeSave(NSDictionary *draft, NSDictionary *expected) {
    NSCAssert(NSThread.isMainThread,@"Theme commits use main thread");
    NSDictionary *old=NMPanelThemeSaved(),*next=NMPanelThemeNormalize(draft);
    if (![old isEqual:NMPanelThemeNormalize(expected)]) return NO;
    for (NSString *name in NMThemeAssets(next)) {
        if (![NSFileManager.defaultManager fileExistsAtPath:NMThemeURL(name).path]) return NO;
    }
    [NSUserDefaults.standardUserDefaults setObject:next forKey:NMThemeKey];
    NMPanelThemeDiscardUnreferenced(NMThemeAssets(old));
    return YES;
}
void NMPanelThemeDiscardUnreferenced(NSArray<NSString *> *names) {
    NSArray *keep=NMThemeAssets(NMPanelThemeSaved());
    for (NSString *name in names) if (NMPanelThemeAssetNameValid(name) && ![keep containsObject:name]) {
        [NMThemeCache() removeObjectForKey:name];
        NSURL *url=NMThemeURL(name);
        dispatch_async(NMThemeIOQueue(), ^{ [NSFileManager.defaultManager removeItemAtURL:url error:NULL]; });
    }
}
// PHPicker file URLs are temporary. The caller invokes this while it has a
// valid representation; take a private local copy before returning.
void NMPanelThemeImportPhoto(NSURL *source, void (^completion)(NSString *,NSError *)) {
    NSError *error=nil;
    NSFileManager *files=NSFileManager.defaultManager;
    NSURL *folder=NMThemeFolder();
    [files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&error];
    NSNumber *size=nil;
    [source getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    NSString *name=[NSUUID.UUID.UUIDString stringByAppendingString:@".jpg"];
    NSURL *scratch=[folder URLByAppendingPathComponent:[name stringByAppendingString:@".import"]];
    NSURL *destination=NMThemeURL(name);
    if (!error && (!size || size.unsignedLongLongValue>80ULL*1024*1024))
        error=[NSError errorWithDomain:@"NCMEnhance.theme" code:1 userInfo:@{NSLocalizedDescriptionKey:@"图片无效或超过 80 MB"}];
    if (!error) [files copyItemAtURL:source toURL:scratch error:&error];
    if (error) { dispatch_async(dispatch_get_main_queue(), ^{ completion(nil,error); }); return; }
    dispatch_async(NMThemeIOQueue(), ^{
        CGImageSourceRef imageSource=CGImageSourceCreateWithURL((__bridge CFURLRef)scratch,NULL);
        NSDictionary *options=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@1600,
            (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
        CGImageRef image=imageSource ? CGImageSourceCreateThumbnailAtIndex(imageSource,0,(__bridge CFDictionaryRef)options) : NULL;
        NSData *data=image ? UIImageJPEGRepresentation([UIImage imageWithCGImage:image],0.85) : nil;
        NSError *saveError=nil;
        BOOL ok=data.length && [data writeToURL:destination options:NSDataWritingAtomic error:&saveError];
        if (image) CGImageRelease(image);
        if (imageSource) CFRelease(imageSource);
        [files removeItemAtURL:scratch error:NULL];
        if (ok) [destination setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:NULL];
        NSError *problem=saveError ?: [NSError errorWithDomain:@"NCMEnhance.theme" code:2 userInfo:@{NSLocalizedDescriptionKey:@"无法读取或保存图片"}];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok ? name : nil,ok ? nil : problem); });
    });
}

// Plugin UI is intentionally plain. Legacy wallpaper/theme preferences are
// retained for compatibility but never applied to the settings interface.
@implementation NMPanelTableController
- (instancetype)initWithStyle:(UITableViewStyle)style {
    (void)style;
    return [super initWithStyle:UITableViewStylePlain];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    NMInterfaceHierarchyMarkSettingsRoot(self.tableView);
    [self nm_refreshPanelTheme];
}
- (void)nm_refreshPanelTheme {
    if (!self.isViewLoaded) return;
    self.tableView.backgroundColor=UIColor.systemBackgroundColor;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor=UIColor.separatorColor;
}
- (void)nm_setPanelOverlay:(UIView *)overlay {
    self.tableView.backgroundView=overlay;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self nm_refreshPanelTheme];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self nm_refreshPanelTheme];
}
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    // Native table cells retain their normal system backgrounds and selection.
}
@end
