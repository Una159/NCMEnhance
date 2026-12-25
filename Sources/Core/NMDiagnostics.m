#import "NMDiagnostics.h"
#include <math.h>

// One serial file owner. The producer lock protects only a queue swap and
// counters; it is never held across console output, file I/O or dispatch_sync.
static const NSUInteger NMMaxMessageLength=16384;
static const NSUInteger NMMaxPendingCharacters=128*1024;
static const NSUInteger NMMaxPendingLines=1024;
static const unsigned long long NMLogFileLimit=1024*1024;
static const NSUInteger NMLogRetainedBytes=512*1024;
static char NMLogQueueKey;

NSString *NMDiagnosticLogPath(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
}

static dispatch_queue_t NMLogQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue=dispatch_queue_create("com.una159.ncmenhance.diagnostic-io",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_UTILITY,0));
        dispatch_queue_set_specific(queue,&NMLogQueueKey,&NMLogQueueKey,NULL);
    });
    return queue;
}

// Start one byte earlier so a tail that already starts on a line boundary
// does not lose its first complete line. Only the file queue calls this.
static BOOL NMTrimLogIfNeeded(NSString *path) {
    NSDictionary *attributes=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long size=attributes.fileSize;
    if (size<=NMLogFileLimit) return YES;
    NSFileHandle *reader=[NSFileHandle fileHandleForReadingAtPath:path];
    if (!reader) return NO;
    NSData *tail=nil;
    @try {
        [reader seekToFileOffset:size-NMLogRetainedBytes-1];
        tail=[reader readDataOfLength:NMLogRetainedBytes+1];
    } @finally {
        [reader closeFile];
    }
    if (tail.length!=NMLogRetainedBytes+1) return NO;
    const unsigned char *bytes=tail.bytes;
    NSUInteger start=0;
    while (start<tail.length && bytes[start]!='\n') start++;
    if (start<tail.length) start++;
    NSData *complete=[tail subdataWithRange:NSMakeRange(start,tail.length-start)];
    return [complete writeToFile:path options:NSDataWritingAtomic error:nil];
}

static BOOL NMAppendLogBatch(NSData *data) {
    if (!data.length) return NO;
    NSString *path=NMDiagnosticLogPath();
    NSFileHandle *file=[NSFileHandle fileHandleForWritingAtPath:path];
    if (!file) {
        // A failed open on an existing file is not permission to replace it.
        return [data writeToFile:path options:NSDataWritingWithoutOverwriting error:nil];
    }
    BOOL appended=NO;
    @try {
        appended=[file seekToEndReturningOffset:NULL error:nil] && [file writeData:data error:nil];
    } @finally {
        [file closeFile];
    }
    return appended && NMTrimLogIfNeeded(path);
}

@interface NMLogBuffer : NSObject {
    NSLock *_lock;
    NSMutableArray<NSString *> *_lines;
    NSUInteger _characters, _inFlight, _omitted;
    NSUInteger _accepted, _written, _dropped, _failed, _batches;
    BOOL _scheduled;
}
- (void)append:(NSString *)line;
- (NSDictionary *)statistics;
@end

@implementation NMLogBuffer
- (instancetype)init {
    self=[super init];
    if (self) {
        _lock=[NSLock new];
        _lines=[NSMutableArray array];
    }
    return self;
}

- (void)drain {
    [_lock lock];
    NSArray<NSString *> *batch=_lines;
    NSUInteger omitted=_omitted;
    _lines=[NSMutableArray array];
    _characters=0;
    _omitted=0;
    _inFlight=batch.count;
    _scheduled=NO;
    [_lock unlock];

    BOOL written=NO;
    @try {
        NSMutableString *text=[NSMutableString string];
        if (omitted) [text appendFormat:@"[NCMEnhance] skipped %lu queued records\n",(unsigned long)omitted];
        for (NSString *line in batch) {
            NSLog(@"[NCMEnhance] %@",line);
            [text appendString:line];
        }
        written=NMAppendLogBatch([text dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES]);
    } @catch (NSException *exception) {
        NSLog(@"[NCMEnhance] diagnostic write failed: %@",exception.name);
    } @finally {
        [_lock lock];
        _inFlight=0;
        _batches++;
        if (written) _written+=batch.count;
        else _failed+=batch.count;
        [_lock unlock];
    }
}

- (void)append:(NSString *)line {
    [_lock lock];
    @try {
        // Retain the most recent records if the disk stalls. Bound both
        // tiny-record overhead and the space consumed by long messages.
        while (_lines.count && (_lines.count>=NMMaxPendingLines ||
                                _characters+line.length>NMMaxPendingCharacters)) {
            _characters-=_lines.firstObject.length;
            [_lines removeObjectAtIndex:0];
            _omitted++;
            _dropped++;
        }
        [_lines addObject:line];
        _characters+=line.length;
        _accepted++;
        if (!_scheduled) {
            _scheduled=YES;
            // Submit before releasing the lock: every completed append is
            // covered by a queued drain before a subsequent read barrier.
            dispatch_async(NMLogQueue(), ^{ @autoreleasepool { [self drain]; } });
        }
    } @finally {
        [_lock unlock];
    }
}

- (NSDictionary *)statistics {
    [_lock lock];
    NSDictionary *result=@{@"accepted":@(_accepted),@"written":@(_written),
        @"pending":@(_lines.count+_inFlight),@"dropped":@(_dropped),
        @"failed":@(_failed),@"batches":@(_batches)};
    [_lock unlock];
    return result;
}
@end

static NMLogBuffer *NMSharedLogBuffer(void) {
    static NMLogBuffer *buffer;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ buffer=[NMLogBuffer new]; });
    return buffer;
}

void NMDiagnosticLog(NSString *format, ...) {
    va_list args;
    va_start(args,format);
    NSString *message=[[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    if (message.length>NMMaxMessageLength) {
        NSUInteger end=[message rangeOfComposedCharacterSequenceAtIndex:NMMaxMessageLength].location;
        message=[[message substringToIndex:end] stringByAppendingString:@"…"];
    }
    // Format arguments and timestamp belong to the caller. Only the resulting
    // immutable string is retained; the worker never touches UIKit arguments.
    [NMSharedLogBuffer() append:[NSString stringWithFormat:@"[%@] %@\n",[NSDate date],message]];
}

NSDictionary<NSString *,NSNumber *> *NMDiagnosticLogStatistics(void) {
    return [NMSharedLogBuffer() statistics];
}

static NSString *NMReadLogOnQueue(NSError **error) {
    NSString *path=NMDiagnosticLogPath();
    @try {
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) return nil;
        if (!NMTrimLogIfNeeded(path)) {
            if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:1
                          userInfo:@{NSLocalizedDescriptionKey:@"无法安全读取过大的日志。"}];
            return nil;
        }
        return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:error];
    } @catch (NSException *exception) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:2
                          userInfo:@{NSLocalizedDescriptionKey:@"无法读取运行日志。"}];
        return nil;
    }
}

static NSString *NMReadAfterWrites(NSError **error) {
    if (dispatch_get_specific(&NMLogQueueKey)) return NMReadLogOnQueue(error);
    __block NSString *log=nil;
    __block NSError *failure=nil;
    dispatch_sync(NMLogQueue(), ^{ log=NMReadLogOnQueue(&failure); });
    if (error) *error=failure;
    return log;
}

NSString *NMDiagnosticReadLog(void) {
    return NMReadAfterWrites(NULL);
}

// Do not dispatch a live mutable report or a shallow copy to a background
// encoder. Only transport JSON values; fail before writing a partial file.
static id NMDetachedJSONValue(id value, NSUInteger depth) {
    if (depth>64) return nil;
    if (value==NSNull.null) return value;
    if ([value isKindOfClass:NSString.class]) return [value copy];
    if ([value isKindOfClass:NSNumber.class]) return isfinite([value doubleValue]) ? [value copy] : nil;
    if ([value isKindOfClass:NSArray.class]) {
        NSMutableArray *items=[NSMutableArray arrayWithCapacity:[value count]];
        for (id child in value) {
            id item=NMDetachedJSONValue(child,depth+1);
            if (!item) return nil;
            [items addObject:item];
        }
        return [items copy];
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *items=[NSMutableDictionary dictionaryWithCapacity:[value count]];
        for (id key in value) {
            if (![key isKindOfClass:NSString.class]) return nil;
            id item=NMDetachedJSONValue([value objectForKey:key],depth+1);
            if (!item) return nil;
            items[key]=item;
        }
        return [items copy];
    }
    return nil;
}

NSDictionary *NMDiagnosticDetachedJSON(NSDictionary *source) {
    if (![source isKindOfClass:NSDictionary.class]) return nil;
    return NMDetachedJSONValue(source,0);
}

static NSString *NMExportFolder(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-Exports"];
}

NSString *NMDiagnosticExportDirectory(void) {
    NSString *directory=NMExportFolder();
    [[NSFileManager defaultManager] createDirectoryAtPath:directory
        withIntermediateDirectories:YES attributes:nil error:nil];
    return directory;
}

static NSURL *NMStoreExport(NSData *data, NSString *prefix, NSString *extension, NSError **error) {
    if (!data.length) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:3
                           userInfo:@{NSLocalizedDescriptionKey:@"没有可导出的内容。"}];
        return nil;
    }
    NSString *directory=NMExportFolder();
    if (![[NSFileManager defaultManager] createDirectoryAtPath:directory
        withIntermediateDirectories:YES attributes:nil error:error]) return nil;
    NSDateFormatter *formatter=[NSDateFormatter new];
    formatter.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat=@"yyyyMMdd-HHmmss";
    // Two windows exporting in the same second must not overwrite or delete
    // each other's attachment. Never use a user-supplied path component.
    NSString *name=[NSString stringWithFormat:@"%@-%@-%@.%@",prefix,
                    [formatter stringFromDate:[NSDate date]],NSUUID.UUID.UUIDString,extension];
    NSURL *url=[NSURL fileURLWithPath:[directory stringByAppendingPathComponent:name]];
    return [data writeToURL:url options:NSDataWritingAtomic error:error] ? url : nil;
}

NSURL *NMDiagnosticWriteJSONFile(NSDictionary *snapshot, BOOL verification, NSError **error) {
    if (error) *error=nil;
    if (![snapshot isKindOfClass:NSDictionary.class] || ![NSJSONSerialization isValidJSONObject:snapshot]) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:4
                           userInfo:@{NSLocalizedDescriptionKey:@"诊断数据无法转换为 JSON。"}];
        return nil;
    }
    NSData *data=[NSJSONSerialization dataWithJSONObject:snapshot
        options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:error];
    if (!data) return nil;
    return NMStoreExport(data,verification ? @"native-settings-verification" : @"NCMEnhance",@"json",error);
}

NSURL *NMDiagnosticWriteTextFile(NSString *summary, NSError **error) {
    if (error) *error=nil;
    if (!summary.length) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:5
                           userInfo:@{NSLocalizedDescriptionKey:@"缺少诊断摘要。"}];
        return nil;
    }
    NSMutableString *report=[summary mutableCopy];
    NSError *logError=nil;
    NSString *log=NMReadAfterWrites(&logError);
    if (log.length) [report appendFormat:@"\nRuntime log\n-----------\n%@",log];
    else if (logError) [report appendString:@"\n运行日志读取失败，已保留诊断摘要。\n"];
    return NMStoreExport([report dataUsingEncoding:NSUTF8StringEncoding],@"NCMEnhance",@"txt",error);
}

NSURL *NMDiagnosticWriteFullReport(NSString *summary, NSDictionary *snapshot,
                                    NSDictionary *verification, NSError **error) {
    if (error) *error=nil;
    if (!summary.length || ![snapshot isKindOfClass:NSDictionary.class] ||
        ![verification isKindOfClass:NSDictionary.class] ||
        ![NSJSONSerialization isValidJSONObject:snapshot] ||
        ![NSJSONSerialization isValidJSONObject:verification]) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:6
            userInfo:@{NSLocalizedDescriptionKey:@"完整诊断缺少有效数据，请重试。"}];
        return nil;
    }
    // Serialize before creating the file. If either payload fails, do not
    // present an incomplete report as a successful full export.
    NSJSONWritingOptions options=NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys;
    NSData *snapshotData=[NSJSONSerialization dataWithJSONObject:snapshot options:options error:error];
    if (!snapshotData) return nil;
    NSData *verificationData=[NSJSONSerialization dataWithJSONObject:verification options:options error:error];
    if (!verificationData) return nil;
    NSString *snapshotText=[[NSString alloc] initWithData:snapshotData encoding:NSUTF8StringEncoding];
    NSString *verificationText=[[NSString alloc] initWithData:verificationData encoding:NSUTF8StringEncoding];
    if (!snapshotText.length || !verificationText.length) {
        if (error) *error=[NSError errorWithDomain:@"NCMEnhance.Diagnostics" code:7
            userInfo:@{NSLocalizedDescriptionKey:@"诊断 JSON 无法转换为文本。"}];
        return nil;
    }
    NSMutableString *combined=[summary mutableCopy];
    [combined appendFormat:@"\n\n===== BEGIN DIAGNOSTIC SNAPSHOT JSON =====\n%@\n===== END DIAGNOSTIC SNAPSHOT JSON =====\n",snapshotText];
    [combined appendFormat:@"\n===== BEGIN NATIVE SETTINGS VERIFICATION JSON =====\n%@\n===== END NATIVE SETTINGS VERIFICATION JSON =====\n",verificationText];
    // Preserve the existing read barrier and unique atomic TXT export.
    return NMDiagnosticWriteTextFile(combined,error);
}

NSURL *NMDiagnosticWriteConfigurationFile(NSData *encoded, NSError **error) {
    if (error) *error=nil;
    return NMStoreExport(encoded,@"NCMEnhance-settings",@"json",error);
}
