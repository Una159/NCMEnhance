#import "NMPanelThemePolicy.h"
#include <math.h>

static NSNumber *NMThemeNumber(NSDictionary *input, NSString *key, double fallback, double minimum, double maximum) {
    id value=input[key];
    double number=[value isKindOfClass:NSNumber.class] ? [value doubleValue] : fallback;
    return @(isfinite(number) ? MAX(minimum,MIN(maximum,number)) : fallback);
}
BOOL NMPanelThemeAssetNameValid(NSString *name) {
    if (![name isKindOfClass:NSString.class] || name.length!=40 || ![name.pathExtension isEqual:@"jpg"]) return NO;
    return [[NSUUID alloc] initWithUUIDString:name.stringByDeletingPathExtension]!=nil;
}
NSDictionary *NMPanelThemeDefaults(void) {
    return @{@"schema":@1,@"enabled":@NO,@"blur":@0.20,@"brightness":@0.50,@"opacity":@0.90,
             @"material":@0.76,@"radius":@24,@"zoom":@1,@"offsetX":@0,@"offsetY":@0};
}
NSDictionary *NMPanelThemeNormalize(NSDictionary *value) {
    if (![value isKindOfClass:NSDictionary.class]) value=@{};
    NSMutableDictionary *result=[NMPanelThemeDefaults() mutableCopy];
    if ([value[@"enabled"] isKindOfClass:NSNumber.class]) result[@"enabled"]=@([value[@"enabled"] boolValue]);
    result[@"blur"]=NMThemeNumber(value,@"blur",0.20,0,1);
    result[@"brightness"]=NMThemeNumber(value,@"brightness",0.50,0,1);
    result[@"opacity"]=NMThemeNumber(value,@"opacity",0.90,0.1,1);
    result[@"material"]=NMThemeNumber(value,@"material",0.76,0.55,1);
    result[@"radius"]=NMThemeNumber(value,@"radius",24,12,36);
    result[@"zoom"]=NMThemeNumber(value,@"zoom",1,1,2);
    result[@"offsetX"]=NMThemeNumber(value,@"offsetX",0,-1,1);
    result[@"offsetY"]=NMThemeNumber(value,@"offsetY",0,-1,1);
    for (NSString *key in @[@"shared",@"light",@"dark"]) if (NMPanelThemeAssetNameValid(value[key])) result[key]=value[key];
    return [result copy];
}
NSString *NMPanelThemeAssetForAppearance(NSDictionary *value, BOOL dark) {
    NSDictionary *theme=NMPanelThemeNormalize(value);
    return theme[dark ? @"dark" : @"light"] ?: theme[@"shared"];
}
