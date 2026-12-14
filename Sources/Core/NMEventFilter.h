#import <Foundation/Foundation.h>
#import "NMEventStore.h"

typedef NS_ENUM(NSInteger,NMEventFilterLevel) {
    NMEventFilterLevelAll=0,
    NMEventFilterLevelWarning=1,
    NMEventFilterLevelError=2,
    NMEventFilterLevelInfo=3,
    NMEventFilterLevelDebug=4
};

FOUNDATION_EXPORT NSArray<NMEvent *> *NMFilterEvents(NSArray<NMEvent *> *events,
                                                    NSString *query,
                                                    NMEventFilterLevel level);

FOUNDATION_EXPORT NSData *NMExportEvents(NSArray<NMEvent *> *events, NSError **error);
