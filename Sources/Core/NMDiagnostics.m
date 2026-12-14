#import "NMDiagnostics.h"

static NSLock *NMLogLock(void) {
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock=[NSLock new]; });
    return lock;
}

void NMDiagnosticLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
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
        log=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    } @finally {
        [lock unlock];
    }
    return log;
}
