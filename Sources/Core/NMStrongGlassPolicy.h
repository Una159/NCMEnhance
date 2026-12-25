#pragma once
#import <Foundation/Foundation.h>

// These switches are deliberately outside the timed-preview effect mask.
// Strong compatibility owns its own live surfaces, never a saved approval.
static inline NSArray<NSArray<NSString *> *> *NMStrongGlassDescriptors(void) {
    static NSArray *descriptors;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ descriptors=@[
        @[@"strategy",@"全量强兼策略",@"已开启的底栏、播放条和播放页由强兼匹配；底栏与播放条沿用独立渲染选择，其他模块自动选择系统材质。"],
        @[@"navigation",@"导航栏液态化",@"适配当前页面的原生导航栏和可识别的导航容器。"],
        @[@"search",@"搜索栏液态化",@"适配搜索输入框的局部材质，保留文字和输入行为。"],
        @[@"player",@"完整播放页液态化",@"柔化播放器背景及播放控制容器，保留封面、歌词和原始控制。"],
        @[@"lyrics",@"歌词控件液态化",@"仅处理可识别的歌词工具栏，保留歌词内容。"],
        @[@"comments",@"评论工具液态化",@"适配评论输入和操作容器，保留编辑及发送。"],
        @[@"menus",@"菜单面板液态化",@"处理可识别的普通菜单及工具面板，排除系统提示。"],
        @[@"cards",@"卡片液态化",@"适配可见的卡片容器，保留图片、文字和原始点击。"],
        @[@"lists",@"列表液态化",@"仅处理当前可见的少量列表行，滚动时不扫描。"],
        @[@"buttons",@"功能键液态化",@"自动识别高置信度原生及 React Native 按钮；保留宿主点击和按压，未知或敏感控件仅观察。"],
        @[@"settings",@"设置界面液态化",@"适配插件及宿主实际设置页的导航、入口和可见设置行。"]
    ]; });
    return descriptors;
}
static inline NSString *NMStrongGlassID(NSString *role) {
    return [@"interface.strong." stringByAppendingString:role ?: @""];
}
static inline NSString *NMStrongGlassPreferenceKey(NSString *role) {
    return [@"NCMEnhance.StrongGlass." stringByAppendingString:role ?: @""];
}
static inline BOOL NMIsStrongGlassFeature(NSString *identifier) {
    return [identifier hasPrefix:@"interface.strong."];
}
static inline NSString *NMStrongGlassFeatureRole(NSString *identifier) {
    return NMIsStrongGlassFeature(identifier) ? [identifier substringFromIndex:@"interface.strong.".length] : nil;
}
