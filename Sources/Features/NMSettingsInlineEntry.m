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

// Own only the row and a vacant UIKit slot. Never proxy a data source,
// synthesize section indices or call the app's cell/model constructors.
@interface NMInlineSettingsRow : UIControl
@property(nonatomic,weak) UIViewController *host;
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
    UIImageView *chevron=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"]];
    chevron.tintColor=UIColor.tertiaryLabelColor;
    chevron.contentMode=UIViewContentModeCenter;
    UILabel *label=[UILabel new];
    label.text=self.accessibilityLabel;
    label.textColor=UIColor.labelColor;
    label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.adjustsFontForContentSizeCategory=YES;
    label.adjustsFontSizeToFitWidth=YES;
    label.minimumScaleFactor=0.6;
    [label setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[label,chevron]];
    stack.userInteractionEnabled=NO;
    stack.spacing=12;
    stack.layer.cornerRadius=13;
    stack.layer.cornerCurve=kCACornerCurveContinuous;
    stack.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
    stack.layoutMarginsRelativeArrangement=YES;
    stack.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(0,16,0,16);
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:6],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
        [chevron.widthAnchor constraintEqualToConstant:16]
    ]];
    [self addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha=highlighted ? 0.65 : 1;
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
    self.updating=YES;
    @try {
        CGFloat height=MAX(62,ceil([UIFont preferredFontForTextStyle:UIFontTextStyleBody
                                            compatibleWithTraitCollection:root.traitCollection].lineHeight)+32);
        if (self.row && NMVisibleSettingsList(self.list,root)) {
            if (![self ownsSlot]) {
                // The host has reclaimed its slot. Do not fight it on each layout.
                self.rejectedList=self.list;
                [self detach];
                NMEventRecord(NMEventLevelInfo,@"settings.entry",@"inline slot reclaimed by host",nil);
                return;
            }
            if (fabs(CGRectGetHeight(self.row.frame)-height)>0.5) [self placeWithHeight:height];
            return;
        }
        if (self.row) [self detach];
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
        self.row=[[NMInlineSettingsRow alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(list.bounds),height)];
        self.row.host=host;
        [self placeWithHeight:height];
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
            @"originalTopInset":@(self.originalTop)});
    } @finally {
        self.updating=NO;
    }
}
@end

void NMSettingsInlineAttach(UIViewController *host) {
    if (!NSThread.isMainThread || !NMSettingsIsTabHost(host) || !host.viewIfLoaded.window) return;
    NMInlineSettingsPlacement *placement=objc_getAssociatedObject(host,NMInlineEntryKey);
    if (!placement) {
        placement=[NMInlineSettingsPlacement new];
        objc_setAssociatedObject(host,NMInlineEntryKey,placement,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [placement reconcile:host];
}

void NMSettingsInlineScheduleLayout(UIViewController *host) {
    if (!NSThread.isMainThread || !host.viewIfLoaded.window) return;
    NMInlineSettingsPlacement *placement=objc_getAssociatedObject(host,NMInlineEntryKey);
    if (!placement) { if (NMSettingsIsTabHost(host)) NMSettingsInlineAttach(host); return; }
    if (!NMSettingsIsTabHost(host)) { [placement detach]; return; }
    if (placement.queued || placement.updating) return;
    placement.queued=YES;
    __weak UIViewController *weakHost=host;
    dispatch_async(dispatch_get_main_queue(), ^{
        placement.queued=NO;
        UIViewController *owner=weakHost;
        if (owner && objc_getAssociatedObject(owner,NMInlineEntryKey)==placement) {
            if (NMSettingsIsTabHost(owner)) [placement reconcile:owner];
            else [placement detach];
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
    return [NSString stringWithFormat:@"RN 设置宿主 %@ · 列表 %@ · FlashList=%@ · 入口=%@",
        NSStringFromClass(host.class),list ? NSStringFromClass(list.class) : @"未确认",
        list && NMFlashListEvidence(list) ? @"有" : @"无",
        [placement ownsSlot] ? @"已挂载" : @"未挂载"];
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
    preview.row=[[NMInlineSettingsRow alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(list.bounds),62)];
    preview.row.host=host;
    objc_setAssociatedObject(host,NMInlineEntryKey,preview,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [preview placeWithHeight:62];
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
