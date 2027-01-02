#import "NMSlimController.h"
#import "../Features/NMInterfaceVisualAdapter.h"

@interface NMSlimMaterial : UIVisualEffectView
@property(nonatomic,copy) NSString *itemKey;
@end
@implementation NMSlimMaterial @end

static NSMutableSet<NSString *> *glassKeys;
static NSMapTable<UIView *,NMSlimMaterial *> *materials;
static NSString *GlassKey(NSString *key) {
    return [@"NCMEnhance.itemGlass.v1." stringByAppendingString:key];
}
static void RemoveGlass(UIView *v) {
    NMSlimMaterial *glass=[materials objectForKey:v];
    if (!glass) return;
    [materials removeObjectForKey:v];
    [glass removeFromSuperview];
}
static void PositionGlass(UIView *v, NMSlimMaterial *glass) {
    UIView *parent=glass.superview;
    if (!parent || !v.window) return;
    CGRect box=v.bounds;
    if (parent!=v) {
        box=[v convertRect:v.bounds toView:parent];
        box=CGRectInset(box,-4,-2);
    } else if (box.size.height>=40) {
        box=CGRectInset(box,3,2);
    }
    if (CGRectIsEmpty(box)) return;
    if (!CGRectEqualToRect(glass.frame,box)) glass.frame=box;
    CGFloat radius=MIN(16,CGRectGetHeight(box)*0.5);
    if (glass.layer.cornerRadius!=radius) glass.layer.cornerRadius=radius;
    if (glass.hidden!=v.hidden) glass.hidden=v.hidden;
}
static void MountGlass(UIView *v, NSString *key) {
    if (!v.window || !v.superview || v.hidden || CGRectIsEmpty(v.bounds)) return;
    BOOL leaf=[v isKindOfClass:UILabel.class] || [NSStringFromClass(v.class) isEqual:@"RCTTextView"];
    UIView *parent=leaf ? v.superview : v;
    NMSlimMaterial *glass=[materials objectForKey:v];
    if (glass && glass.superview!=parent) {
        RemoveGlass(v);
        glass=nil;
    }
    if (!glass) {
        glass=[[NMSlimMaterial alloc] initWithEffect:NMCreateBarMaterial(NMBarMaterialStandard,NMBarRendererNative,NULL)];
        glass.userInteractionEnabled=NO;
        glass.accessibilityElementsHidden=YES;
        glass.clipsToBounds=YES;
        glass.layer.cornerCurve=kCACornerCurveContinuous;
        if (!leaf) glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [materials setObject:glass forKey:v];
        if (leaf) [parent insertSubview:glass belowSubview:v];
        else [parent insertSubview:glass atIndex:0];
    }
    glass.itemKey=key;
    PositionGlass(v,glass);
}
void NMSlimLayout(UIView *v) {
    if (!materials.count || !v.window) return;
    NMSlimMaterial *glass=[materials objectForKey:v];
    if (glass) PositionGlass(v,glass);
}


static NSArray<NSArray<NSString *> *> *groups;
static NSMutableSet<NSString *> *enabled;
static NSMapTable<UIView *, NSString *> *owned;
static NSHashTable<UIView *> *pending;
static BOOL queued, refreshing, initialScan;
static BOOL active[3];
static void UpdateGroups(void) {
    for (NSInteger i=0;i<3;i++) {
        active[i]=NO;
        for (NSString *title in groups[i]) {
            NSString *key=[NSString stringWithFormat:@"NCMEnhance.slim.v1.%ld.%@",(long)i,title];
            if ([enabled containsObject:key] || [glassKeys containsObject:key]) { active[i]=YES; break; }
        }
    }
}
static __weak UIView *checking;

static NSString *Key(NSInteger group, NSString *title) {
    return [NSString stringWithFormat:@"NCMEnhance.slim.v1.%ld.%@",(long)group,title];
}
static BOOL Is(UIView *v, NSString *name) {
    return [NSStringFromClass(v.class) isEqualToString:name];
}
static BOOL In(CGFloat x, CGFloat low, CGFloat high) { return x>=low && x<=high; }

static NSString *Label(UIView *v) {
    NSString *s=nil;
    if ([v isKindOfClass:UILabel.class]) s=((UILabel *)v).text;
    else if ([v isKindOfClass:UIButton.class]) s=((UIButton *)v).currentTitle;
    if (!s.length) s=v.accessibilityLabel;
    return [[s stringByReplacingOccurrencesOfString:@" " withString:@""] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
static NSString *Find(UIView *v, NSArray<NSString *> *titles, NSInteger depth) {
    if (depth<0) return nil;
    NSString *s=Label(v);
    for (NSString *title in titles) {
        if ([s isEqualToString:title] || [s hasPrefix:[title stringByAppendingString:@","]] ||
            [s hasPrefix:[title stringByAppendingString:@"，"]]) return title;
    }
    for (UIView *child in v.subviews) {
        NSString *match=Find(child,titles,depth-1);
        if (match) return match;
    }
    return nil;
}
static UIView *Ancestor(UIView *v, NSString *name) {
    for (int i=0; v && i<12; i++,v=v.superview) if (Is(v,name)) return v;
    return nil;
}
static void Apply(UIView *v, NSInteger group, NSString *title) {
    if (!v || !title) return;
    NSString *key=Key(group,title);
    if ([glassKeys containsObject:key]) {
        MountGlass(v,key);
        return;
    }
    if (![enabled containsObject:key]) return;
    RemoveGlass(v);
    if (!v.hidden || checking==v || [owned objectForKey:v]) {
        [owned setObject:key forKey:v];
        if (!v.hidden) v.hidden=YES;
    }
}
static void Inspect(UIView *v) {
    UIWindow *window=v.window;
    if (!window || window.windowLevel!=UIWindowLevelNormal || v==window) return;
    CGFloat w=v.bounds.size.width,h=v.bounds.size.height,W=window.bounds.size.width;
    if (w<8 || h<8 || W<250) return;
    BOOL rn=Is(v,@"RCTView");
    if (active[1] && rn && In(w,0.57*W,0.93*W) && (In(h,41,59)||In(h,119,139)) &&
        Ancestor(v,@"RNCMaskedView")) {
        if (In(h,119,139)) {
            if (Find(v,@[@"您的VIP特权已失效",@"VIP特权已失效",@"每日打卡，加速等级成长",@"每日打卡",@"去打卡",@"黑胶VIP期待您的回访",@"立即开通",@"续费"],5) ||
                Find(v,@[@"黑胶VIP"],4)) Apply(v,1,@"会员推广卡片");
        } else {
            if (Is(v.superview,@"RCTScrollContentView")) Apply(v,1,Find(v,groups[1],4));
        }
        return;
    }
    // The profile carousel is a horizontal React Native scroll content view.
    if (active[2] && rn && In(h,98,118) && In(w,68,104) && Is(v.superview,@"RCTScrollContentView") &&
        In(v.superview.bounds.size.height,98,118) && v.superview.bounds.size.width>W &&
        Ancestor(v,@"RCTCustomScrollView")) {
        NSArray *cards=v.superview.subviews;
        if (cards.count!=6 || !Find(cards.firstObject,@[@"听歌排行"],3)) return;
        NSUInteger i=[cards indexOfObjectIdenticalTo:v];
        if (i<6) Apply(v,2,groups[2][i]);
        return;
    }
    if (active[2] && rn && In(w,45,105) && In(h,14,24) && Ancestor(v,@"BVLinearGradient")) {
        if (Find(v,@[@"4元开通VIP",@"开通VIP"],4)) Apply(v,2,@"头像旁会员入口");
    }
    if (active[2] && rn && In(w,W-8,W+8) && In(h,30,40) && In(v.superview.bounds.size.height,140,160) &&
        Find(v,@[@"AI小助理"],4)) Apply(v,2,@"AI小助理");
    if (active[2] && rn && In(w,100,240) && In(h,14,28) && In(v.superview.bounds.size.height,40,48) &&
        Find(v,@[@"别错过属于你的年度报告"],2)) Apply(v,2,@"创作者中心年度报告");
    if (!active[0] || w>120 || h>55 || (![v isKindOfClass:UILabel.class] && ![v isKindOfClass:UIButton.class] && !Is(v,@"RCTTextView"))) return;
    NSString *label=Label(v);
    if (!label || ![groups[0] containsObject:label]) return;
    CGRect r=[v convertRect:v.bounds toView:window];
    if (!In(CGRectGetMidY(r),window.safeAreaInsets.top,window.safeAreaInsets.top+66)) return;
    UIView *target=v;
    for (UIView *p=v.superview;p;p=p.superview) {
        if (p.bounds.size.height>76) break;
        if (p.bounds.size.width>=W*0.55) {
            if (Find(p,@[@"推荐",@"心动",@"播客"],4)) Apply(target,0,label);
            break;
        }
        if (p.bounds.size.width<=110 && [p isKindOfClass:UIControl.class]) target=p;
    }
}

static void ReleaseView(UIView *v) {
    if ([owned objectForKey:v]) {
        [owned removeObjectForKey:v];
        v.hidden=NO;
    }
}

// React Native lays out these siblings at absolute offsets. Keep Yoga's
// frames intact and own only translations we can undo exactly.
static NSMapTable<UIView *,NSValue *> *sidebarOffsets;
static void CompactSidebars(void) {
    for (UIView *view in sidebarOffsets.keyEnumerator.allObjects) {
        NSValue *value=[sidebarOffsets objectForKey:view];
        if (value && CGAffineTransformEqualToTransform(view.transform,value.CGAffineTransformValue))
            view.transform=CGAffineTransformIdentity;
    }
    [sidebarOffsets removeAllObjects];
    if (!active[1]) return;
    NSMutableSet<UIView *> *parents=[NSMutableSet set];
    for (UIView *v in owned.keyEnumerator.allObjects) {
        if (v.window && [[owned objectForKey:v] hasPrefix:@"NCMEnhance.slim.v1.1."] &&
            Is(v.superview,@"RCTScrollContentView") && Ancestor(v,@"RNCMaskedView"))
            [parents addObject:v.superview];
    }
    for (UIView *parent in parents) {
        NSArray<UIView *> *children=[parent.subviews sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGFloat ay=CGRectGetMinY(a.frame), by=CGRectGetMinY(b.frame);
            return ay<by ? NSOrderedAscending : ay>by ? NSOrderedDescending : NSOrderedSame;
        }];
        CGFloat end=-CGFLOAT_MAX, removed=0;
        for (UIView *child in children) {
            CGRect box=child.frame;
            if (CGRectGetWidth(box)<parent.bounds.size.width*0.65) continue;
            CGFloat top=CGRectGetMinY(box), bottom=CGRectGetMaxY(box);
            if (child.hidden && [[owned objectForKey:child] hasPrefix:@"NCMEnhance.slim.v1.1."]) {
                removed+=MAX(0,bottom-MAX(top,end));
                end=MAX(end,bottom);
                continue;
            }
            if (removed<=0 || child.hidden || top<end-0.5 || !CGAffineTransformIsIdentity(child.transform)) continue;
            CGAffineTransform shift=CGAffineTransformMakeTranslation(0,-removed);
            [sidebarOffsets setObject:[NSValue valueWithCGAffineTransform:shift] forKey:child];
            child.transform=shift;
        }
    }
}

static void Drain(void) {
    queued=NO;
    NSArray *batch=pending.allObjects;
    [pending removeAllObjects];
    if (!enabled.count && !glassKeys.count) return;
    BOOL sidebarChanged=NO;
    for (UIView *v in batch) {
        if (Is(v.superview,@"RCTScrollContentView") && Ancestor(v,@"RNCMaskedView")) sidebarChanged=YES;
        if ([owned objectForKey:v]) {
            if (!v.window) { ReleaseView(v); continue; }
            [owned removeObjectForKey:v];
            checking=v;
        }
        NMSlimMaterial *old=[materials objectForKey:v];
        if (old) old.itemKey=@"";
        Inspect(v);
        if (old && !old.itemKey.length && [materials objectForKey:v]==old) RemoveGlass(v);
        if (checking==v && ![owned objectForKey:v]) v.hidden=NO;
        checking=nil;
    }
    if (sidebarChanged) CompactSidebars();
}

void NMSlimAttached(UIView *v) {
    if ((!enabled.count && !glassKeys.count) || [v isKindOfClass:NMSlimMaterial.class]) return;
    if (!v.window) {
        RemoveGlass(v);
        BOOL reflow=[sidebarOffsets objectForKey:v]!=nil || [[owned objectForKey:v] hasPrefix:@"NCMEnhance.slim.v1.1."];
        ReleaseView(v);
        if (reflow && !refreshing) dispatch_async(dispatch_get_main_queue(), ^{ CompactSidebars(); });
        return;
    }
    if (!(active[0] && ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIButton.class])) &&
        !Is(v,@"RCTView") && !Is(v,@"RCTTextView")) return;
    [pending addObject:v];
    if (Is(v,@"RCTTextView")) {
        UIView *ancestor=v.superview;
        for (int i=0; ancestor && i<4; i++,ancestor=ancestor.superview)
            if (Is(ancestor,@"RCTView")) [pending addObject:ancestor];
    }
    if (!queued) {
        queued=YES;
        dispatch_async(dispatch_get_main_queue(), ^{ Drain(); });
    }
}

static void Snapshot(UIView *v) {
    if (!v || [v isKindOfClass:NMSlimMaterial.class] || (v.hidden && ![owned objectForKey:v])) return;
    NMSlimAttached(v);
    for (UIView *child in v.subviews) Snapshot(child);
}

void NMSlimAppeared(void) {
    if ((!enabled.count && !glassKeys.count) || refreshing) return;
    if (initialScan) return;
    initialScan=YES;
    refreshing=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        refreshing=NO;
        if (!enabled.count && !glassKeys.count) return;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState!=UISceneActivationStateForegroundActive) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows)
                if (window.windowLevel==UIWindowLevelNormal && !window.hidden) Snapshot(window);
        }
    });
}

void NMSlimStart(void) {
    groups=@[
        @[@"年报",@"听书",@"免费听",@"AI写歌"],
        @[@"会员推广卡片",@"免费听VIP歌曲",@"我的消息",@"我的会员",@"装扮中心",@"创作者中心",@"AI写歌",@"最近播放",@"定时关闭",@"商城",@"云村有票",@"云推歌",@"我的客服",@"更多"],
        @[@"听歌排行",@"第 2 张卡片",@"第 3 张卡片",@"第 4 张卡片",@"第 5 张卡片",@"上架卡片",@"头像旁会员入口",@"AI小助理",@"创作者中心年度报告"]
    ];
    glassKeys=[NSMutableSet set];
    materials=[NSMapTable weakToStrongObjectsMapTable];
    sidebarOffsets=[NSMapTable weakToStrongObjectsMapTable];
    owned=[NSMapTable weakToStrongObjectsMapTable];
    pending=[NSHashTable weakObjectsHashTable];
    enabled=[NSMutableSet set];
    [groups enumerateObjectsUsingBlock:^(NSArray<NSString *> *titles,NSUInteger section,BOOL *stop){
        for (NSString *title in titles) {
            NSString *key=Key(section,title);
            if ([NSUserDefaults.standardUserDefaults boolForKey:key]) [enabled addObject:key];
            else if ([NSUserDefaults.standardUserDefaults boolForKey:GlassKey(key)]) [glassKeys addObject:key];
        }
    }];
    UpdateGroups();
}

@implementation NMSlimController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"功能键外观";
    UISegmentedControl *mode=[[UISegmentedControl alloc] initWithItems:@[@"隐藏",@"液态玻璃"]];
    mode.selectedSegmentIndex=glassKeys.count || !enabled.count ? 1 : 0;
    [mode addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView=mode;
}
- (BOOL)glassMode {
    return [(UISegmentedControl *)self.navigationItem.titleView selectedSegmentIndex]==1;
}
- (void)modeChanged:(UISegmentedControl *)sender {
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return groups.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return groups[section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"首页顶部频道",@"侧栏",@"我的"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"同一项只能选择隐藏或液态玻璃。两个开关都关闭时恢复原样。";
    return section==2 ? @"第 2 至第 5 张按位置生效，推荐内容可能变化。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSString *title=groups[path.section][path.row];
    cell.textLabel.text=title;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    UISwitch *toggle=[UISwitch new];
    toggle.accessibilityLabel=[([self glassMode] ? @"液态玻璃，" : @"隐藏，") stringByAppendingString:title];
    toggle.accessibilityIdentifier=Key(path.section,title);
    toggle.on=[([self glassMode] ? glassKeys : enabled) containsObject:toggle.accessibilityIdentifier];
    [toggle addTarget:self action:@selector(change:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView=toggle;
    return cell;
}
- (void)change:(UISwitch *)sender {
    NSString *key=sender.accessibilityIdentifier;
    BOOL glass=[self glassMode];
    NSMutableSet *selection=glass ? glassKeys : enabled;
    if (sender.on) {
        [selection addObject:key];
        [(glass ? enabled : glassKeys) removeObject:key];
    } else {
        [selection removeObject:key];
    }
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    [defaults setBool:[enabled containsObject:key] forKey:key];
    [defaults setBool:[glassKeys containsObject:key] forKey:GlassKey(key)];
    if (![enabled containsObject:key]) {
        for (UIView *v in owned.keyEnumerator.allObjects)
            if ([[owned objectForKey:v] isEqualToString:key]) ReleaseView(v);
    }
    if (![glassKeys containsObject:key]) {
        for (UIView *v in materials.keyEnumerator.allObjects)
            if ([[materials objectForKey:v].itemKey isEqual:key]) RemoveGlass(v);
    }
    UpdateGroups();
    CompactSidebars();
    initialScan=NO;
    NMSlimAppeared();
}
@end
