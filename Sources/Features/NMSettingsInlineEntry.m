#import "NMSettingsEntry.h"
#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMEventStore.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <string.h>

static const void *NMInlineEntryKey=&NMInlineEntryKey;

BOOL NMSettingsIsTabHost(UIViewController *host) {
    if (!host) return NO;
    Class legacy=NSClassFromString(@"NMSettingTabViewController");
    if (legacy && object_getClass(host)==legacy) return YES;
    Class rn=NSClassFromString(@"NEReactViewController");
    Class page=NSClassFromString(@"NMRCTPageViewController");
    if ((!rn || ![host isKindOfClass:rn]) && (!page || ![host isKindOfClass:page])) return NO;
    SEL selector=NSSelectorFromString(@"moduleName");
    Method method=class_getInstanceMethod(host.class,selector);
    if (!method || method_getNumberOfArguments(method)!=2) return NO;
    char type[16]={0};
    method_getReturnType(method,type,sizeof(type));
    if (type[0]!='@') return NO;
    @try {
        id module=((id(*)(id,SEL))objc_msgSend)(host,selector);
        return [module isKindOfClass:NSString.class] &&
            ([(NSString *)module isEqualToString:@"rn-setting"] ||
             [(NSString *)module isEqualToString:@"rn-setting@index"]);
    } @catch (__unused NSException *exception) { return NO; }
}

// Value-only style sample. Never move, clone, or retain a React cell or its content.
@interface NMInlineRowStyle : NSObject
@property(nonatomic,strong) UIFont *font;
@property(nonatomic,strong) UIColor *textColor;
@property(nonatomic,strong) UIColor *backgroundColor;
@property(nonatomic,strong) UIColor *arrowColor;
@property(nonatomic,assign) CGFloat height;
@property(nonatomic,assign) CGFloat leading;
@property(nonatomic,assign) CGFloat trailing;
@property(nonatomic,assign) CGFloat arrowSize;
@property(nonatomic,assign) BOOL sampled;
@property(nonatomic,assign) BOOL sampledArrow;
@end
@implementation NMInlineRowStyle
@end

static NMInlineRowStyle *NMInlineDefaultStyle(UITraitCollection *traits) {
    NMInlineRowStyle *style=[NMInlineRowStyle new];
    style.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody compatibleWithTraitCollection:traits];
    style.textColor=UIColor.labelColor;
    style.arrowColor=UIColor.tertiaryLabelColor;
    style.height=MAX(48,ceil(style.font.lineHeight+22));
    style.leading=16;
    style.trailing=16;
    style.arrowSize=13;
    return style;
}

// A React text view may hold an attributed NSString rather than a UILabel.
// Read only known object getters on known text-view classes; no KVC or ivar reads.
static NSAttributedString *NMInlineReactText(UIView *view) {
    NSString *name=NSStringFromClass(view.class);
    if (![name isEqual:@"RCTTextView"] && ![name isEqual:@"RCTParagraphComponentView"]) return nil;
    for (NSString *getter in @[@"attributedText",@"textStorage"]) {
        SEL selector=NSSelectorFromString(getter);
        Method method=class_getInstanceMethod(view.class,selector);
        if (!method || method_getNumberOfArguments(method)!=2) continue;
        char type[16]={0};
        method_getReturnType(method,type,sizeof(type));
        if (type[0]!='@') continue;
        @try {
            id value=((id(*)(id,SEL))objc_msgSend)(view,selector);
            if ([value isKindOfClass:NSAttributedString.class]) return value;
        } @catch (__unused NSException *exception) {}
    }
    return nil;
}

static BOOL NMInlineVisibleStyleNode(UIView *view) {
    return view && !view.hidden && view.alpha>0.05 &&
        ![view.accessibilityIdentifier isEqual:@"NCMEnhance.inlineEntry"] &&
        ![view isKindOfClass:UIVisualEffectView.class];
}

static CGFloat NMInlineLeading(CGRect rect, CGRect bounds, BOOL rtl) {
    return rtl ? CGRectGetMaxX(bounds)-CGRectGetMaxX(rect) : CGRectGetMinX(rect)-CGRectGetMinX(bounds);
}
static CGFloat NMInlineTrailing(CGRect rect, CGRect bounds, BOOL rtl) {
    return rtl ? CGRectGetMinX(rect)-CGRectGetMinX(bounds) : CGRectGetMaxX(bounds)-CGRectGetMaxX(rect);
}

// One bounded pass over the visible list. Prefer a leading title inside a
// compact, wide row, not a section group, banner, trailing value or switch.
static NMInlineRowStyle *NMInlineSampleStyle(UIScrollView *list) {
    NMInlineRowStyle *style=NMInlineDefaultStyle(list.traitCollection);
    CGRect visible=list.bounds;
    CGFloat width=CGRectGetWidth(visible);
    if (!list.window || width<120) return style;
    BOOL rtl=list.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:list];
    UIView *bestRow=nil;
    CGFloat bestScore=CGFLOAT_MAX;
    for (NSUInteger i=0;i<queue.count;i++) {
        UIView *view=queue[i];
        if (!NMInlineVisibleStyleNode(view)) continue;
        if (view!=list && [view isKindOfClass:UIScrollView.class]) continue;
        CGRect rect=[view convertRect:view.bounds toView:list];
        if (view!=list && !CGRectIntersectsRect(rect,visible)) continue;
        UIFont *font=nil;
        UIColor *color=nil;
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label=(UILabel *)view;
            font=label.font;
            color=label.textColor;
            if (label.numberOfLines>1) font=nil;
        } else {
            NSAttributedString *value=NMInlineReactText(view);
            if (value.length) {
                NSDictionary *attributes=[value attributesAtIndex:0 effectiveRange:NULL];
                id f=attributes[NSFontAttributeName], c=attributes[NSForegroundColorAttributeName];
                if ([f isKindOfClass:UIFont.class]) font=f;
                if ([c isKindOfClass:UIColor.class]) color=c;
            }
        }
        CGFloat leading=NMInlineLeading(rect,visible,rtl);
        if (font && font.pointSize>=12 && font.pointSize<=25 && leading>=0 && leading<=width*0.25 &&
            CGRectGetHeight(rect)<=MAX(42,font.lineHeight*1.5)) {
            for (UIView *row=view.superview;row && row!=list;row=row.superview) {
                CGRect rr=[row convertRect:row.bounds toView:list];
                CGFloat h=CGRectGetHeight(rr);
                if (h>88) break;
                if (h<40 || CGRectGetWidth(rr)<width*0.65) continue;
                if (fabs(CGRectGetMidY(rr)-CGRectGetMidY(rect))>h*0.24) continue;
                CGFloat score=MAX(0,CGRectGetMinY(rr)-CGRectGetMinY(visible))+leading*0.15;
                if ([row isKindOfClass:UIControl.class] || (row.accessibilityTraits & UIAccessibilityTraitButton)) score-=32;
                if (score>=bestScore) break;
                bestScore=score;
                bestRow=row;
                style.sampled=YES;
                style.font=font;
                style.textColor=color ?: UIColor.labelColor;
                style.height=MAX(h,ceil(font.lineHeight+12));
                style.leading=MAX(8,MIN(leading,width*0.25));
                UIColor *bg=row.backgroundColor;
                style.backgroundColor=(bg && CGColorGetAlpha(bg.CGColor)>0.05) ? bg : nil;
                break;
            }
        }
        for (UIView *child in view.subviews) {
            if (queue.count>=128) break;
            [queue addObject:child];
        }
    }
    if (!bestRow) return style;
    // Infer accessory geometry only from a small trailing image in this row.
    // Keep our own standard chevron; never reuse a host image or action.
    CGRect rowRect=[bestRow convertRect:bestRow.bounds toView:list];
    NSMutableArray<UIView *> *accessories=[NSMutableArray arrayWithObject:bestRow];
    for (NSUInteger i=0;i<accessories.count;i++) {
        UIView *view=accessories[i];
        if (!NMInlineVisibleStyleNode(view)) continue;
        if ([view isKindOfClass:UIImageView.class]) {
            CGRect rect=[view convertRect:view.bounds toView:list];
            CGFloat trailing=NMInlineTrailing(rect,visible,rtl);
            CGFloat w=CGRectGetWidth(rect),h=CGRectGetHeight(rect);
            if (w>=6 && w<=28 && h>=8 && h<=28 && trailing>=4 && trailing<=width*0.18 &&
                fabs(CGRectGetMidY(rect)-CGRectGetMidY(rowRect))<12) {
                style.arrowSize=MAX(9,MIN(20,h));
                style.trailing=trailing;
                UIImageView *image=(UIImageView *)view;
                if (image.image.renderingMode==UIImageRenderingModeAlwaysTemplate && image.tintColor)
                    style.arrowColor=image.tintColor;
                style.sampledArrow=YES;
                break;
            }
        }
        for (UIView *child in view.subviews) {
            if (accessories.count>=40) break;
            [accessories addObject:child];
        }
    }
    return style;
}

// Own only one flat row and a vacant UIKit slot; never change RN data sources.
@interface NMInlineSettingsRow : UIControl
@property(nonatomic,weak) UIViewController *host;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UIImageView *chevron;
@property(nonatomic,strong) NMInlineRowStyle *style;
- (void)applyStyle:(NMInlineRowStyle *)style;
@end

@implementation NMInlineSettingsRow
- (instancetype)initWithFrame:(CGRect)frame {
    self=[super initWithFrame:frame];
    if (!self) return nil;
    NMInterfaceHierarchyMarkSettingsRoot(self);
    self.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    self.accessibilityIdentifier=@"NCMEnhance.inlineEntry";
    self.isAccessibilityElement=YES;
    self.accessibilityTraits=UIAccessibilityTraitButton;
    self.accessibilityLabel=@"NCMEnhance";
    self.accessibilityHint=@"打开插件设置";
    self.titleLabel=[UILabel new];
    self.titleLabel.text=self.accessibilityLabel;
    self.titleLabel.adjustsFontSizeToFitWidth=YES;
    self.titleLabel.minimumScaleFactor=0.75;
    self.titleLabel.userInteractionEnabled=NO;
    self.chevron=[UIImageView new];
    self.chevron.contentMode=UIViewContentModeCenter;
    self.chevron.userInteractionEnabled=NO;
    [self addSubview:self.titleLabel];
    [self addSubview:self.chevron];
    [self applyStyle:NMInlineDefaultStyle(self.traitCollection)];
    [self addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)applyStyle:(NMInlineRowStyle *)style {
    self.style=style;
    self.titleLabel.font=style.font;
    self.titleLabel.textColor=style.textColor;
    self.backgroundColor=style.backgroundColor ?: UIColor.clearColor;
    self.chevron.tintColor=style.arrowColor;
    self.chevron.image=[UIImage systemImageNamed:@"chevron.forward"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:style.arrowSize weight:UIImageSymbolWeightRegular]];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=CGRectGetWidth(self.bounds),h=CGRectGetHeight(self.bounds);
    CGFloat lead=self.style.leading,trail=self.style.trailing;
    CGFloat arrow=MAX(14,self.style.arrowSize+3);
    BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat textWidth=MAX(0,w-lead-trail-arrow-10);
    self.titleLabel.frame=CGRectMake(rtl ? w-lead-textWidth : lead,0,textWidth,h);
    self.titleLabel.textAlignment=rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    self.chevron.frame=CGRectMake(rtl ? trail : w-trail-arrow,0,arrow,h);
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.titleLabel.alpha=highlighted ? 0.55 : 1;
    self.chevron.alpha=self.titleLabel.alpha;
}
- (void)openSettings {
    UIViewController *host=self.host;
    if (self.window && host.viewIfLoaded.window==self.window && [self isDescendantOfView:host.viewIfLoaded])
        NMSettingsEntryOpen(host);
}
@end

static BOOL NMVisibleSettingsList(UIScrollView *list, UIView *root) {
    if (!list || !root.window || list.window!=root.window || !list.userInteractionEnabled) return NO;
    for (UIView *node=list; node; node=node.superview) {
        if (node.hidden || node.alpha<0.05 || !node.userInteractionEnabled) return NO;
        if (node==root) break;
        if (!node.superview) return NO;
    }
    CGRect visible=CGRectIntersection(root.bounds,[list convertRect:list.bounds toView:root]);
    return !CGRectIsEmpty(visible) && CGRectGetWidth(visible)>=CGRectGetWidth(root.bounds)*0.65 &&
        CGRectGetHeight(visible)>=MAX(160,CGRectGetHeight(root.bounds)*0.45);
}

static BOOL NMIsRNScroll(UIScrollView *list, UIView *root) {
    Class rnScroll=NSClassFromString(@"RCTScrollView");
    if (!list || !root) return NO;
    for (UIView *node=list; node && node!=root; node=node.superview) {
        NSString *name=NSStringFromClass(object_getClass(node));
        if ((rnScroll && [node isKindOfClass:rnScroll]) ||
            [name isEqual:@"RCTCustomScrollView"] ||
            [name isEqual:@"RCTScrollViewComponentView"]) return YES;
    }
    return NO;
}

// FlashList is backed by a React scroll view; a settings page can also
// contain other scroll views for banners or horizontal controls. Use its
// concrete container classes as evidence, never copy or move virtual cells.
static BOOL NMFlashListEvidence(UIScrollView *list) {
    if (!list.window) return NO;
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:list];
    for (NSUInteger i=0; i<queue.count; i++) {
        UIView *node=queue[i];
        NSString *name=NSStringFromClass(object_getClass(node));
        if ([name isEqual:@"RNFlashList.AutoLayoutView"] ||
            [name isEqual:@"RNFlashList.CellContainer"]) return YES;
        if (node!=list && [node isKindOfClass:UIScrollView.class]) continue;
        for (UIView *child in node.subviews) {
            if (queue.count>=48) break;
            [queue addObject:child];
        }
    }
    return NO;
}

static UIScrollView *NMFindSettingsList(UIView *root) {
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    UIScrollView *found=nil;
    NSUInteger bestScore=0;
    BOOL tied=NO, limited=NO;
    for (NSUInteger i=0; i<queue.count; i++) {
        UIView *node=queue[i];
        if (node.hidden || node.alpha<0.05 || !node.userInteractionEnabled ||
            [node isKindOfClass:UITableViewCell.class] || [node isKindOfClass:UICollectionReusableView.class] ||
            [node isKindOfClass:UIVisualEffectView.class] ||
            [NSStringFromClass(object_getClass(node)) isEqual:@"RNFlashList.CellContainer"]) continue;
        BOOL scroll=[node isKindOfClass:UIScrollView.class];
        if (scroll) {
            UIScrollView *list=(UIScrollView *)node;
            BOOL native=[list isKindOfClass:UITableView.class] || [list isKindOfClass:UICollectionView.class];
            BOOL react=NMIsRNScroll(list,root);
            if ((native || react) && NMVisibleSettingsList(list,root) &&
                !list.alwaysBounceHorizontal && list.contentSize.width<=CGRectGetWidth(list.bounds)+1) {
                NSUInteger score=react && NMFlashListEvidence(list) ? 3 : native ? 2 : 1;
                if (score>bestScore) { found=list; bestScore=score; tied=NO; }
                else if (score==bestScore && found!=list) tied=YES;
                continue; // Never descend into reusable cells.
            }
        }
        for (UIView *child in node.subviews) {
            if (queue.count>=160) { limited=YES; break; }
            [queue addObject:child];
        }
    }
    // A bounded search may not establish uniqueness for generic scroll
    // views. Only a unique, explicitly evidenced FlashList can survive it.
    return !tied && (!limited || bestScore==3) ? found : nil;
}

typedef NS_ENUM(NSUInteger, NMInlineSlot) {
    NMInlineSlotNone, NMInlineSlotHeader, NMInlineSlotFooter, NMInlineSlotInset
};

@interface NMInlineSettingsPlacement : NSObject
@property(nonatomic,weak) UIScrollView *list;
@property(nonatomic,weak) UIScrollView *rejectedList;
@property(nonatomic,strong) NMInlineSettingsRow *row;
@property(nonatomic,assign) NMInlineSlot slot;
@property(nonatomic,assign) CGFloat originalTop;
@property(nonatomic,assign) CGFloat installedTop;
@property(nonatomic,assign) BOOL queued;
@property(nonatomic,assign) BOOL updating;
@property(nonatomic,assign) BOOL reportedMissing;
@property(nonatomic,assign) NSTimeInterval firstAttempt;
@property(nonatomic,assign) NSTimeInterval lastAttempt;
@property(nonatomic,assign) NSUInteger retryCount;
@property(nonatomic,assign) NSUInteger styleAttempts;
@property(nonatomic,assign) NSUInteger styleRetryCount;
@property(nonatomic,assign) NSTimeInterval lastStyleAttempt;
@property(nonatomic,assign) CGFloat styleWidth;
@property(nonatomic,strong) UITraitCollection *styleTraits;
- (void)reconcile:(UIViewController *)host;
- (void)detach;
@end

@implementation NMInlineSettingsPlacement
- (BOOL)ownsSlot {
    if (!self.list || !self.row) return NO;
    UITableView *table=(UITableView *)self.list;
    switch (self.slot) {
        case NMInlineSlotHeader: return table.tableHeaderView==self.row;
        case NMInlineSlotFooter: return table.tableFooterView==self.row;
        case NMInlineSlotInset: return self.row.superview==self.list &&
            fabs(self.list.contentInset.top-self.installedTop)<0.5;
        case NMInlineSlotNone: return NO;
    }
    return NO;
}
- (void)detach {
    UIScrollView *list=self.list;
    UITableView *table=(UITableView *)list;
    if (self.slot==NMInlineSlotHeader && table.tableHeaderView==self.row) table.tableHeaderView=nil;
    if (self.slot==NMInlineSlotFooter && table.tableFooterView==self.row) table.tableFooterView=nil;
    if (self.slot==NMInlineSlotInset && list && fabs(list.contentInset.top-self.installedTop)<0.5) {
        UIEdgeInsets inset=list.contentInset;
        inset.top=self.originalTop;
        list.contentInset=inset;
    }
    [self.row removeFromSuperview];
    self.row=nil;
    self.list=nil;
    self.slot=NMInlineSlotNone;
    self.styleAttempts=0;
    self.styleRetryCount=0;
    self.styleTraits=nil;
    self.styleWidth=0;
    self.firstAttempt=0;
    self.lastAttempt=0;
    self.retryCount=0;
}
- (NMInlineRowStyle *)styleForList:(UIScrollView *)list {
    self.styleAttempts++;
    self.lastStyleAttempt=NSProcessInfo.processInfo.systemUptime;
    self.styleWidth=CGRectGetWidth(list.bounds);
    self.styleTraits=list.traitCollection;
    return NMInlineSampleStyle(list);
}
- (void)placeWithHeight:(CGFloat)height {
    UIScrollView *list=self.list;
    UITableView *table=(UITableView *)list;
    CGFloat width=CGRectGetWidth(list.bounds);
    if (self.slot==NMInlineSlotInset) {
        // Reserve scrollable space above item zero. Do not jump to the top
        // when the user has already scrolled, or touch other inset edges.
        CGPoint offset=list.contentOffset;
        BOOL atTop=fabs(offset.y+list.adjustedContentInset.top)<=1;
        UIEdgeInsets inset=list.contentInset;
        self.installedTop=self.originalTop+height;
        inset.top=self.installedTop;
        self.row.frame=CGRectMake(0,-height,width,height);
        if (!self.row.superview) [list addSubview:self.row];
        list.contentInset=inset;
        if (atTop) offset.y=-list.adjustedContentInset.top;
        if (!CGPointEqualToPoint(offset,list.contentOffset)) list.contentOffset=offset;
    } else {
        self.row.frame=CGRectMake(0,0,width,height);
        if (self.slot==NMInlineSlotHeader) table.tableHeaderView=self.row;
        else table.tableFooterView=self.row;
    }
}
- (NMInlineSlot)freeSlot:(UIScrollView *)list root:(UIView *)root {
    if ([list isKindOfClass:UITableView.class]) {
        UITableView *table=(UITableView *)list;
        if (!table.tableHeaderView) return NMInlineSlotHeader;
        if (!table.tableFooterView) return NMInlineSlotFooter;
        return NMInlineSlotNone;
    }
    UICollectionViewLayout *layout=[list isKindOfClass:UICollectionView.class] ? ((UICollectionView *)list).collectionViewLayout : nil;
    if ([layout isKindOfClass:UICollectionViewFlowLayout.class] &&
        ((UICollectionViewFlowLayout *)layout).scrollDirection!=UICollectionViewScrollDirectionVertical)
        return NMInlineSlotNone;
    // RN settings commonly provide a native top inset. Reserve additional
    // space without replacing it; non-RN layouts retain the strict gate.
    BOOL react=NMIsRNScroll(list,root);
    CGFloat top=list.contentInset.top;
    BOOL validTop=isfinite(top) && (react ? (top>=0 && top<=CGRectGetHeight(list.bounds)*0.25) : fabs(top)<=0.5);
    if (!list.scrollEnabled || list.refreshControl || list.alwaysBounceHorizontal ||
        list.contentSize.width>CGRectGetWidth(list.bounds)+1 || !validTop)
        return NMInlineSlotNone;
    return NMInlineSlotInset;
}
- (void)reconcile:(UIViewController *)host {
    UIView *root=host.viewIfLoaded;
    if (self.updating || !root.window || NMInterfaceHierarchyIsSettingsView(root)) return;
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (!self.firstAttempt) self.firstAttempt=now;
    if (!self.row && self.lastAttempt && now-self.lastAttempt<0.055) return;
    self.lastAttempt=now;
    self.updating=YES;
    @try {
        if (self.row && NMVisibleSettingsList(self.list,root)) {
            if (![self ownsSlot]) {
                // The host has reclaimed its slot. Do not fight it on each layout.
                self.rejectedList=self.list;
                [self detach];
                NMEventRecord(NMEventLevelInfo,@"settings.entry",@"inline slot reclaimed by host",nil);
                return;
            }
            UITraitCollection *traits=self.list.traitCollection;
            BOOL contextChanged=!self.styleTraits ||
                [traits hasDifferentColorAppearanceComparedToTraitCollection:self.styleTraits] ||
                ![traits.preferredContentSizeCategory isEqual:self.styleTraits.preferredContentSizeCategory] ||
                fabs(CGRectGetWidth(self.list.bounds)-self.styleWidth)>1;
            if (contextChanged) { self.styleAttempts=0; self.styleRetryCount=0; }
            if (contextChanged || (!self.row.style.sampled && self.styleAttempts<3 && now-self.lastStyleAttempt>=0.18)) {
                NMInlineRowStyle *style=[self styleForList:self.list];
                [self.row applyStyle:style];
                if (fabs(CGRectGetHeight(self.row.frame)-style.height)>0.5)
                    [self placeWithHeight:style.height];
                NMEventRecord(NMEventLevelInfo,@"settings.entry",@"inline style refreshed",@{
                    @"sampled":@(style.sampled),@"sampledArrow":@(style.sampledArrow),
                    @"fontSize":@(style.font.pointSize),@"height":@(style.height),
                    @"leading":@(style.leading),@"trailing":@(style.trailing)});
            }
            return;
        }
        if (self.row) [self detach];
        if (!self.firstAttempt) self.firstAttempt=now;
        UIScrollView *list=NMFindSettingsList(root);
        NMInlineSlot slot=list && list!=self.rejectedList ? [self freeSlot:list root:root] : NMInlineSlotNone;
        if (!slot) {
            if (!self.reportedMissing) NMEventRecord(NMEventLevelInfo,@"settings.entry",
                @"waiting for an available settings list slot",@{@"listFound":@(list!=nil)});
            self.reportedMissing=YES;
            return;
        }
        self.reportedMissing=NO;
        self.list=list;
        self.slot=slot;
        self.originalTop=list.contentInset.top;
        NMInlineRowStyle *style=[self styleForList:list];
        self.row=[[NMInlineSettingsRow alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(list.bounds),style.height)];
        self.row.host=host;
        [self.row applyStyle:style];
        [self placeWithHeight:style.height];
        if (![self ownsSlot]) {
            self.rejectedList=list;
            [self detach];
            return;
        }
        NSString *position=slot==NMInlineSlotHeader ? @"header" : (slot==NMInlineSlotFooter ? @"footer" : (NMIsRNScroll(list,root) ? @"react-scroll" : @"collection"));
        NMEventRecord(NMEventLevelInfo,@"settings.entry",@"inline settings entry installed",@{@"slot":position,
            @"listClass":NSStringFromClass(object_getClass(list)),
            @"flashListEvidence":@(NMFlashListEvidence(list)),
            @"rowHeight":@(CGRectGetHeight(self.row.frame)),
            @"originalTopInset":@(self.originalTop),
            @"firstAttemptToMountMs":@((NSProcessInfo.processInfo.systemUptime-self.firstAttempt)*1000),
            @"styleSampled":@(style.sampled),@"arrowSampled":@(style.sampledArrow),
            @"fontSize":@(style.font.pointSize),@"leading":@(style.leading),@"trailing":@(style.trailing)});
        self.retryCount=0;
    } @finally {
        self.updating=NO;
    }
}
@end

// Retry only this confirmed page during its initial RN mount, never a global scan.
// The first eligible layout is synchronous; later callbacks are coalesced.
static void NMInlineRetry(UIViewController *host, NMInlineSettingsPlacement *placement) {
    BOOL needsRow=!placement.row && placement.retryCount<4;
    BOOL needsStyle=placement.row && !placement.row.style.sampled && placement.styleAttempts<3 && placement.styleRetryCount<3;
    if (placement.queued || placement.updating || (!needsRow && !needsStyle)) return;
    NSTimeInterval delay=needsRow ? 0.075*(1u<<placement.retryCount) : 0.20;
    if (needsRow) placement.retryCount++;
    else placement.styleRetryCount++;
    placement.queued=YES;
    __weak UIViewController *weakHost=host;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(), ^{
        placement.queued=NO;
        UIViewController *owner=weakHost;
        if (!owner || objc_getAssociatedObject(owner,NMInlineEntryKey)!=placement ||
            !owner.viewIfLoaded.window || owner.viewIfLoaded.hidden ||
            NMInterfaceHierarchyIsSettingsView(owner.viewIfLoaded) || !NMSettingsIsTabHost(owner)) return;
        [placement reconcile:owner];
        NMInlineRetry(owner,placement);
    });
}

void NMSettingsInlineAttach(UIViewController *host) {
    if (!NSThread.isMainThread || !NMSettingsIsTabHost(host) || !host.viewIfLoaded.window) return;
    NMInlineSettingsPlacement *placement=objc_getAssociatedObject(host,NMInlineEntryKey);
    if (!placement) {
        placement=[NMInlineSettingsPlacement new];
        objc_setAssociatedObject(host,NMInlineEntryKey,placement,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!placement.updating) {
        [placement reconcile:host];
        NMInlineRetry(host,placement);
    }
}

void NMSettingsInlineScheduleLayout(UIViewController *host) {
    if (!NSThread.isMainThread || !host.viewIfLoaded.window) return;
    NMInlineSettingsPlacement *placement=objc_getAssociatedObject(host,NMInlineEntryKey);
    if (!placement) { if (NMSettingsIsTabHost(host)) NMSettingsInlineAttach(host); return; }
    if (!NMSettingsIsTabHost(host)) { [placement detach]; return; }
    if (placement.updating) return;
    if (!placement.row) {
        // A newly mounted RN list can be available now, before the next run loop.
        [placement reconcile:host];
        NMInlineRetry(host,placement);
        return;
    }
    if (placement.queued) return;
    placement.queued=YES;
    __weak UIViewController *weakHost=host;
    dispatch_async(dispatch_get_main_queue(), ^{
        placement.queued=NO;
        UIViewController *owner=weakHost;
        if (owner && objc_getAssociatedObject(owner,NMInlineEntryKey)==placement) {
            if (NMSettingsIsTabHost(owner)) {
                [placement reconcile:owner];
                NMInlineRetry(owner,placement);
            } else [placement detach];
        }
    });
}

#pragma mark - Explicit visual-debug settings preview

static UIViewController *NMVisualDebugSettingsHost(UIView *target) {
    for (UIResponder *responder=target; responder; responder=responder.nextResponder) {
        if ([responder isKindOfClass:UIViewController.class] && NMSettingsIsTabHost((UIViewController *)responder))
            return (UIViewController *)responder;
    }
    return nil;
}

static UIScrollView *NMVisualDebugSelectedList(UIView *target, UIViewController *host) {
    UIView *root=host.viewIfLoaded;
    UIScrollView *candidate=NMFindSettingsList(root);
    if (candidate && (target==candidate || [target isDescendantOfView:candidate])) return candidate;
    return nil;
}

NSString *NMInspectSettingsTarget(UIView *target) {
    UIViewController *host=NMVisualDebugSettingsHost(target);
    if (!host) return nil;
    UIScrollView *list=NMVisualDebugSelectedList(target,host);
    NMInlineSettingsPlacement *placement=objc_getAssociatedObject(host,NMInlineEntryKey);
    return [NSString stringWithFormat:@"RN 设置宿主 %@ · 列表 %@ · FlashList=%@ · 入口=%@ · 样式采样=%@",
        NSStringFromClass(host.class),list ? NSStringFromClass(list.class) : @"未确认",
        list && NMFlashListEvidence(list) ? @"有" : @"无",
        [placement ownsSlot] ? @"已挂载" : @"未挂载", placement.row.style.sampled ? @"宿主行" : @"默认"];
}

dispatch_block_t NMPreviewSettingsTarget(UIView *target, NSString **message) {
    UIViewController *host=NMVisualDebugSettingsHost(target);
    if (!host) return nil;
    UIScrollView *list=NMVisualDebugSelectedList(target,host);
    if (!list) { *message=@"请选择 RN 设置主列表内的控件"; return nil; }
    NMInlineSettingsPlacement *existing=objc_getAssociatedObject(host,NMInlineEntryKey);
    if ([existing ownsSlot]) { *message=@"正式入口已挂载，避免重复"; return nil; }
    if (existing.row || existing.updating || existing.queued) {
        *message=@"正式入口正在处理，稍后重新点选"; return nil;
    }
    NMInlineSettingsPlacement *preview=[NMInlineSettingsPlacement new];
    NMInlineSlot slot=[preview freeSlot:list root:host.viewIfLoaded];
    if (!slot) { *message=@"宿主没有可用列表位置"; return nil; }
    preview.list=list;
    preview.slot=slot;
    preview.originalTop=list.contentInset.top;
    NMInlineRowStyle *style=[preview styleForList:list];
    preview.row=[[NMInlineSettingsRow alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(list.bounds),style.height)];
    preview.row.host=host;
    [preview.row applyStyle:style];
    objc_setAssociatedObject(host,NMInlineEntryKey,preview,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [preview placeWithHeight:style.height];
    if (![preview ownsSlot]) {
        [preview detach];
        objc_setAssociatedObject(host,NMInlineEntryKey,existing,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        *message=@"宿主拒绝预览位置";
        return nil;
    }
    __weak UIViewController *weakHost=host;
    *message=@"临时 RN 设置入口已挂载；撤销后恢复正式入口状态";
    return ^{
        UIViewController *owner=weakHost;
        if (owner && objc_getAssociatedObject(owner,NMInlineEntryKey)==preview) {
            [preview detach];
            objc_setAssociatedObject(owner,NMInlineEntryKey,existing,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else {
            [preview detach];
        }
    };
}
