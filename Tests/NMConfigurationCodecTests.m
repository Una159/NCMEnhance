#import <Foundation/Foundation.h>
#include <string.h>
#import "../Sources/Core/NMVisualPolicy.h"
#import "../Sources/Core/NMConfigurationCodec.h"

static void Require(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
static NSData *JSON(NSString *value) { return [value dataUsingEncoding:NSUTF8StringEncoding]; }

int main(void) {
    @autoreleasepool {
        NSSet *known=[NSSet setWithArray:@[@"one",@"two"]];
        NSError *error=nil;
        NSData *encoded=NMConfigurationEncode(@{@"one":@YES,@"two":@NO},&error);
        Require(encoded!=nil && error==nil,@"encode booleans");
        NMConfigurationImport *roundTrip=NMConfigurationDecode(encoded,known,&error);
        Require(roundTrip && [roundTrip.features[@"one"] boolValue] &&
                ![roundTrip.features[@"two"] boolValue] && !roundTrip.unknownIdentifiers.count,@"round trip");
        error=nil;
        NMConfigurationImport *partial=NMConfigurationDecode(JSON(@"{\"format\":\"NCMEnhance.settings\",\"version\":1,\"features\":{\"one\":true,\"future\":false}}"),known,&error);
        Require(partial.features.count==1 && [partial.unknownIdentifiers isEqual:@[@"future"]],@"unknown ignored");
        NSArray *invalid=@[@"{}",@"[]",@"not json",
          @"{\"format\":\"NCMEnhance.settings\",\"version\":true,\"features\":{\"one\":true}}",
          @"{\"format\":\"NCMEnhance.settings\",\"version\":2,\"features\":{\"one\":true}}",
          @"{\"format\":\"NCMEnhance.settings\",\"version\":1,\"features\":{\"one\":1}}",
          @"{\"format\":\"NCMEnhance.settings\",\"version\":1,\"features\":{\"future\":true}}"];
        for (NSString *sample in invalid) {
            error=nil;
            Require(!NMConfigurationDecode(JSON(sample),known,&error) && error!=nil,@"reject invalid data");
        }
        error=nil;
        Require(!NMConfigurationDecode([NSMutableData dataWithLength:NMConfigurationMaximumBytes+1],known,&error),@"reject oversized");
        error=nil;
        Require(!NMConfigurationEncode(@{},&error) && error.code==NMConfigurationErrorNoKnownFeatures,@"reject empty backup");
        error=nil;
        Require(!NMConfigurationEncode(@{@"one":@2},&error),@"reject numeric values");
        error=nil;
        NSString *largeKey=[@"" stringByPaddingToLength:NMConfigurationMaximumBytes withString:@"x" startingAtIndex:0];
        Require(!NMConfigurationEncode(@{largeKey:@YES},&error) && error.code==NMConfigurationErrorInvalidData,@"reject oversized export");
        error=nil;
        NSData *partialExport=NMConfigurationEncode(@{@"one":@NO},&error);
        NMConfigurationImport *partialRoundTrip=NMConfigurationDecode(partialExport,known,&error);
        Require(partialRoundTrip.features.count==1 && partialRoundTrip.features[@"two"]==nil,@"partial backup preserves omitted keys");
        NSURL *fileURL=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        NSData *fixture=JSON(@"{\"format\":\"NCMEnhance.settings\",\"version\":1,\"features\":{\"one\":true}}");
        Require([fixture writeToURL:fileURL options:NSDataWritingAtomic error:nil],@"write file fixture");
        error=nil;
        Require([NMConfigurationReadFile(fileURL,&error) isEqual:fixture] && error==nil,@"read bounded backup");
        NSData *maximum=[NSMutableData dataWithLength:NMConfigurationMaximumBytes];
        Require([maximum writeToURL:fileURL options:NSDataWritingAtomic error:nil],@"write maximum file");
        error=nil;
        Require(NMConfigurationReadFile(fileURL,&error).length==NMConfigurationMaximumBytes,@"accept exact size limit");
        NSData *oversized=[NSMutableData dataWithLength:NMConfigurationMaximumBytes+1];
        Require([oversized writeToURL:fileURL options:NSDataWritingAtomic error:nil],@"write oversized file");
        error=nil;
        Require(!NMConfigurationReadFile(fileURL,&error) && error.code==NMConfigurationErrorInvalidData,@"reject oversized file");
        [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
        error=nil;
        Require(!NMConfigurationReadFile(fileURL,&error) && error!=nil,@"report missing file");
        error=nil;
        Require(!NMConfigurationReadFile([NSURL URLWithString:@"https://example.com/file.json"],&error) && error!=nil,@"reject non-file URL");
        NSURL *tempDirectory=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        error=nil;
        Require(!NMConfigurationReadFile(tempDirectory,&error) &&
                error.code==NMConfigurationErrorInvalidData,@"reject directories");
        Require([[NSData data] writeToURL:fileURL options:NSDataWritingAtomic error:nil],@"write empty fixture");
        error=nil;
        Require(!NMConfigurationReadFile(fileURL,&error) &&
                error.code==NMConfigurationErrorInvalidData,@"reject empty file");
        NSMutableData *multiChunk=[NSMutableData dataWithLength:100*1024];
        memset(multiChunk.mutableBytes,0x61,multiChunk.length);
        Require([multiChunk writeToURL:fileURL options:NSDataWritingAtomic error:nil],@"write multi-chunk fixture");
        Require([NMConfigurationReadFile(fileURL,&error) isEqual:multiChunk] && error==nil,@"read all chunks and clear previous error");
        [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
        error=[NSError errorWithDomain:@"previous" code:1 userInfo:nil];
        Require(NMConfigurationDecode(encoded,known,&error)!=nil && error==nil,@"successful decode clears previous error");
        error=[NSError errorWithDomain:@"previous" code:1 userInfo:nil];
        Require(NMConfigurationEncode(@{@"one":@YES},&error)!=nil && error==nil,@"successful encode clears previous error");
        NSSet *splitKeys=[NSSet setWithArray:@[NMTabGlassID,NMPlaybarGlassID,NMTabShadowID,NMPlaybarShadowID]];
        NSData *legacy=NMConfigurationEncode(@{@"interface.glass_surface":@YES,@"interface.floating_shadow":@NO,
                                               @"future":@YES},&error);
        NMConfigurationImport *converted=NMConfigurationDecode(legacy,splitKeys,&error);
        Require([converted.features isEqual:@{NMTabGlassID:@YES,NMPlaybarGlassID:@YES,
                  NMTabShadowID:@NO,NMPlaybarShadowID:@NO}],@"old JSON expands to independent bars");
        Require([converted.unknownIdentifiers isEqual:@[@"future"]],@"only unknown keys reported");
        NSData *mixed=NMConfigurationEncode(@{@"interface.glass_surface":@YES,NMTabGlassID:@NO},&error);
        NMConfigurationImport *override=NMConfigurationDecode(mixed,splitKeys,&error);
        Require([override.features isEqual:@{NMTabGlassID:@NO,NMPlaybarGlassID:@YES}],
                   @"explicit split opt-out wins; omitted shadow stays untouched");
        NSDictionary *separate=@{NMTabGlassID:@YES,NMPlaybarGlassID:@NO,NMTabShadowID:@NO,NMPlaybarShadowID:@YES};
        NSData *exported=NMConfigurationEncode(separate,&error);
        Require([NMConfigurationDecode(exported,splitKeys,&error).features isEqual:separate],@"split controls round trip");
        NSData *invalidLegacy=JSON(@"{\"format\":\"NCMEnhance.settings\",\"version\":1,\"features\":{\"interface.glass_surface\":1,\"interface.tab_glass\":false}}");
        Require(!NMConfigurationDecode(invalidLegacy,splitKeys,&error) && error.code==NMConfigurationErrorInvalidFeatures,
                   @"validate all legacy values before expanding");
        NSLog(@"Configuration codec tests passed");
    }
    return 0;
}
