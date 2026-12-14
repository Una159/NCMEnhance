#import "NMConfigurationCodec.h"
#import <CoreFoundation/CoreFoundation.h>

NSString *const NMConfigurationErrorDomain=@"NCMEnhance.Configuration";
NSUInteger const NMConfigurationMaximumBytes=256*1024;

@interface NMConfigurationImport ()
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *features;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *unknownIdentifiers;
@end
@implementation NMConfigurationImport
@end

static void NMConfigurationFail(NSError **error, NMConfigurationErrorCode code, NSString *message) {
    if (error) *error=[NSError errorWithDomain:NMConfigurationErrorDomain code:code
                                     userInfo:@{NSLocalizedDescriptionKey:message}];
}

NSData *NMConfigurationReadFile(NSURL *url, NSError **error) {
    if (!url.isFileURL) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"请选择本地配置文件。");
        return nil;
    }
    NSFileHandle *handle=[NSFileHandle fileHandleForReadingFromURL:url error:error];
    if (!handle) return nil;
    NSData *data=nil;
    @try {
        data=[handle readDataOfLength:NMConfigurationMaximumBytes+1];
    } @catch (NSException *exception) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"无法读取配置文件。");
    } @finally {
        [handle closeFile];
    }
    if (data.length>NMConfigurationMaximumBytes) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"文件超过 256 KB。");
        return nil;
    }
    return data;
}

static BOOL NMConfigurationBoolean(id value) {
    return [value isKindOfClass:NSNumber.class] &&
           CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID();
}

NMConfigurationImport *NMConfigurationDecode(NSData *data, NSSet<NSString *> *knownIdentifiers, NSError **error) {
    if (!data.length || data.length>NMConfigurationMaximumBytes) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"文件为空或超过 256 KB。");
        return nil;
    }
    id root=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:NSDictionary.class]) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"文件不是有效的配置 JSON。");
        return nil;
    }
    id version=root[@"version"];
    if (![root[@"format"] isEqual:@"NCMEnhance.settings"] ||
        ![version isKindOfClass:NSNumber.class] || NMConfigurationBoolean(version) ||
        ![version isEqual:@1] || ![root[@"features"] isKindOfClass:NSDictionary.class]) {
        NMConfigurationFail(error,NMConfigurationErrorUnsupportedFormat,@"配置格式或版本不受支持。");
        return nil;
    }
    NSMutableDictionary *recognized=[NSMutableDictionary dictionary];
    NSMutableArray *unknown=[NSMutableArray array];
    NSDictionary *input=root[@"features"];
    for (id key in input) {
        id value=input[key];
        if (![key isKindOfClass:NSString.class] || !NMConfigurationBoolean(value)) {
            NMConfigurationFail(error,NMConfigurationErrorInvalidFeatures,@"开关值必须为 true 或 false。");
            return nil;
        }
        if ([knownIdentifiers containsObject:key]) recognized[key]=value;
        else [unknown addObject:key];
    }
    if (!recognized.count) {
        NMConfigurationFail(error,NMConfigurationErrorNoKnownFeatures,@"没有当前版本支持的功能开关。");
        return nil;
    }
    [unknown sortUsingSelector:@selector(compare:)];
    NMConfigurationImport *result=[NMConfigurationImport new];
    result.features=recognized;
    result.unknownIdentifiers=unknown;
    return result;
}

NSData *NMConfigurationEncode(NSDictionary<NSString *,NSNumber *> *features, NSError **error) {
    if (![features isKindOfClass:NSDictionary.class] || !features.count) {
        NMConfigurationFail(error,NMConfigurationErrorNoKnownFeatures,@"没有可导出的功能开关。");
        return nil;
    }
    for (id key in features) {
        if (![key isKindOfClass:NSString.class] || !NMConfigurationBoolean(features[key])) {
            NMConfigurationFail(error,NMConfigurationErrorInvalidFeatures,@"开关值必须为 true 或 false。");
            return nil;
        }
    }
    NSDictionary *root=@{@"format":@"NCMEnhance.settings",@"version":@1,@"features":features};
    NSData *data=[NSJSONSerialization dataWithJSONObject:root
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:error];
    if (data.length>NMConfigurationMaximumBytes) {
        NMConfigurationFail(error,NMConfigurationErrorInvalidData,@"配置超过 256 KB，无法导出。");
        return nil;
    }
    return data;
}
