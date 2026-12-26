#import "NMPanelTheme.h"
#import "../Core/NMPanelThemePolicy.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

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

@interface NMPanelBackground : UIView
@property(nonatomic,strong) UIImageView *imageView;
@property(nonatomic,strong) UIVisualEffectView *blurView;
@property(nonatomic,strong) UIView *shade;
@property(nonatomic,copy) NSString *asset;
@property(nonatomic,copy) NSDictionary *theme;
@end
@implementation NMPanelBackground
- (instancetype)initWithFrame:(CGRect)frame {
    self=[super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds=YES;
    self.userInteractionEnabled=NO;
    self.imageView=[UIImageView new];
    self.imageView.contentMode=UIViewContentModeScaleAspectFill;
    self.blurView=[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    self.shade=[UIView new];
    [self addSubview:self.imageView]; [self addSubview:self.blurView]; [self addSubview:self.shade];
    return self;
}
- (void)configure:(NSDictionary *)theme traits:(UITraitCollection *)traits {
    self.theme=theme;
    self.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.imageView.alpha=[theme[@"opacity"] doubleValue];
    self.blurView.alpha=[theme[@"blur"] doubleValue];
    CGFloat brightness=[theme[@"brightness"] doubleValue];
    self.shade.backgroundColor=brightness<0.5 ? [UIColor.blackColor colorWithAlphaComponent:(0.5-brightness)*1.3] :
        [UIColor.whiteColor colorWithAlphaComponent:(brightness-0.5)*0.65];
    NSString *asset=NMPanelThemeAssetForAppearance(theme, traits.userInterfaceStyle==UIUserInterfaceStyleDark);
    if (![asset isEqual:self.asset] && (asset || self.asset)) {
        self.asset=asset;
        self.imageView.image=nil;
        UIImage *cached=[NMThemeCache() objectForKey:asset ?: @""];
        if (cached) self.imageView.image=cached;
        else if (asset) {
            __weak NMPanelBackground *weakSelf=self;
            dispatch_async(NMThemeIOQueue(), ^{
                UIImage *result=[UIImage imageWithContentsOfFile:NMThemeURL(asset).path];
                if (result) {
                    NSUInteger cost=(NSUInteger)(result.size.width*result.size.height*result.scale*result.scale*4);
                    [NMThemeCache() setObject:result forKey:asset cost:cost];
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    NMPanelBackground *current=weakSelf;
                    if ([current.asset isEqual:asset]) { current.imageView.image=result; [current setNeedsLayout]; }
                });
            });
        }
    }
    self.blurView.hidden=!asset;
    self.shade.hidden=!asset;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds=self.bounds;
    CGFloat w=CGRectGetWidth(bounds),h=CGRectGetHeight(bounds);
    CGSize size=self.imageView.image.size;
    CGFloat scale=size.width>0 && size.height>0 ? MAX(w/size.width,h/size.height)*[self.theme[@"zoom"] doubleValue] : 0;
    CGFloat iw=size.width*scale,ih=size.height*scale;
    CGFloat x=(w-iw)/2.0+(iw-w)/2.0*[self.theme[@"offsetX"] doubleValue];
    CGFloat y=(h-ih)/2.0+(ih-h)/2.0*[self.theme[@"offsetY"] doubleValue];
    self.imageView.frame=scale>0 ? CGRectMake(x,y,iw,ih) : bounds;
    self.blurView.frame=bounds; self.shade.frame=bounds;
}
@end

@interface NMPanelCellState : NSObject
@property(nonatomic,strong) UIBackgroundConfiguration *originalConfiguration;
@property(nonatomic,strong) UIColor *originalColor;
@property(nonatomic,strong) UIView *originalView;
@end
@implementation NMPanelCellState
@end
static char NMPanelCellKey;
static void NMPanelStyleCell(UITableViewCell *cell, NSDictionary *theme) {
    NMPanelCellState *state=objc_getAssociatedObject(cell,&NMPanelCellKey);
    if (![theme[@"enabled"] boolValue]) {
        if (state) {
            cell.backgroundConfiguration=state.originalConfiguration;
            if (!state.originalConfiguration) cell.backgroundView=state.originalView;
            cell.backgroundColor=state.originalColor;
            objc_setAssociatedObject(cell,&NMPanelCellKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!state) {
        state=[NMPanelCellState new]; state.originalConfiguration=cell.backgroundConfiguration;
        state.originalColor=cell.backgroundColor; state.originalView=cell.backgroundView;
        objc_setAssociatedObject(cell,&NMPanelCellKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // One wallpaper blur per page. Cards use a legible semantic translucent
    // fill, not an expensive live blur or falsely labelled native glass per cell.
    UIBackgroundConfiguration *configuration=[UIBackgroundConfiguration listGroupedCellConfiguration];
    configuration.backgroundColor=[UIColor.secondarySystemGroupedBackgroundColor colorWithAlphaComponent:[theme[@"material"] doubleValue]];
    configuration.cornerRadius=[theme[@"radius"] doubleValue];
    configuration.backgroundInsets=NSDirectionalEdgeInsetsMake(2,0,2,0);
    cell.backgroundConfiguration=configuration;
    cell.backgroundColor=UIColor.clearColor;
}

@interface NMPanelTableController ()
@property(nonatomic,strong) NMPanelBackground *nm_background;
@property(nonatomic,strong) UIView *nm_originalBackground;
@property(nonatomic,strong) UIColor *nm_originalColor;
@property(nonatomic,strong) UIView *nm_overlay;
@property(nonatomic,assign) UITableViewCellSeparatorStyle nm_originalSeparator;
@property(nonatomic,assign) BOOL nm_themeInstalled;
@property(nonatomic,copy) NSDictionary *nm_resolvedTheme;
@end
@implementation NMPanelTableController
- (NSDictionary *)nm_currentTheme { return self.nm_themeDraft ?: NMPanelThemeSaved(); }
- (void)nm_refreshPanelTheme {
    if (!self.isViewLoaded) return;
    NSDictionary *theme=[self nm_currentTheme];
    self.nm_resolvedTheme=theme;
    UITableView *table=self.tableView;
    if ([theme[@"enabled"] boolValue]) {
        if (!self.nm_themeInstalled) {
            self.nm_originalBackground=table.backgroundView;
            self.nm_originalColor=table.backgroundColor;
            self.nm_originalSeparator=table.separatorStyle;
            self.nm_background=[NMPanelBackground new];
            self.nm_themeInstalled=YES;
        }
        [self.nm_background configure:theme traits:self.traitCollection];
        table.backgroundView=self.nm_background;
        table.backgroundColor=UIColor.clearColor;
        table.separatorStyle=UITableViewCellSeparatorStyleNone;
        if (self.nm_overlay) {
            self.nm_overlay.frame=self.nm_background.bounds;
            self.nm_overlay.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
            [self.nm_background addSubview:self.nm_overlay];
        }
    } else if (self.nm_themeInstalled) {
        [self.nm_overlay removeFromSuperview];
        if (table.backgroundView==self.nm_background) table.backgroundView=self.nm_overlay ?: self.nm_originalBackground;
        table.backgroundColor=self.nm_originalColor;
        table.separatorStyle=self.nm_originalSeparator;
        self.nm_themeInstalled=NO; self.nm_background=nil; self.nm_originalBackground=nil;
    }
    for (UITableViewCell *cell in table.visibleCells) NMPanelStyleCell(cell,theme);
}
- (void)nm_setPanelOverlay:(UIView *)overlay {
    [self.nm_overlay removeFromSuperview];
    self.nm_overlay=overlay;
    if (self.nm_themeInstalled) [self nm_refreshPanelTheme];
    else self.tableView.backgroundView=overlay;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self nm_refreshPanelTheme]; }
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self nm_refreshPanelTheme]; }
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection])
        [self nm_refreshPanelTheme];
}
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    NMPanelStyleCell(cell,self.nm_resolvedTheme ?: [self nm_currentTheme]);
}
@end
