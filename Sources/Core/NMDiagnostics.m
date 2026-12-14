#import "NMDiagnostics.h"

static NSLock *NMLogLock(void) {
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock=[NSLock new]; });
    return lock;
}

// Bound the file while preserving complete UTF-8 lines from the recent tail.
// The caller holds NMLogLock while reading and replacing the file.
static void NMTrimLogIfNeeded(NSString *path) {
    const unsigned long long limit=1024*1024;
    const NSUInteger keep=512*1024;
    NSDictionary *attributes=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long size=[attributes fileSize];
    if (size<=limit) return;
    NSFileHandle *reader=[NSFileHandle fileHandleForReadingAtPath:path];
    if (!reader) return;
    NSData *tail=nil;
    @try {
        [reader seekToFileOffset:size-keep];
        tail=[reader readDataToEndOfFile];
    } @finally {
        [reader closeFile];
    }
    if (!tail) return;
    const unsigned char *bytes=tail.bytes;
    NSUInteger start=0;
    while (start<tail.length && bytes[start]!='\n') start++;
    if (start<tail.length) start++;
    NSData *complete=[tail subdataWithRange:NSMakeRange(start,tail.length-start)];
    [complete writeToFile:path options:NSDataWritingAtomic error:nil];
}

void NMDiagnosticLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    // Limit large messages without splitting composed characters.
    if (message.length>16384) {
        NSRange prefix=[message rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,16384)];
        message=[[message substringToIndex:NSMaxRange(prefix)] stringByAppendingString:@"…"];
    }
    NSLog(@"[NCMEnhance] %@", message);
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], message];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSLock *lock=NMLogLock();
    [lock lock];
    @try {
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [data writeToFile:path atomically:YES];
        } else {
            NSFileHandle *handle=[NSFileHandle fileHandleForWritingAtPath:path];
            if (handle) {
                @try { [handle seekToEndOfFile]; [handle writeData:data]; }
                @finally { [handle closeFile]; }
            }
        }
        NMTrimLogIfNeeded(path);
    } @catch (NSException *exception) {
        NSLog(@"[NCMEnhance] diagnostic log write failed: %@", exception.reason);
    } @finally {
        [lock unlock];
    }
}

NSString *NMDiagnosticReadLog(void) {
    NSLock *lock=NMLogLock();
    [lock lock];
    NSString *log=nil;
    @try {
        NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
        NMTrimLogIfNeeded(path);
        log=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    } @finally {
        [lock unlock];
    }
    return log;
}
