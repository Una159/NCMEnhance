#import <Foundation/Foundation.h>
#import "NMEventStore.h"

typedef NS_ENUM(NSInteger,NMEventFilterLevel) {
    NMEventFilterLevelAll=0,
    NMEventFilterLevelWarning=1,
    NMEventFilterLevelError=2
};

FOUNDATION_EXPORT NSArray<NMEvent *> *NMFilterEvents(NSArray<NMEvent *> *events,
                                                    NSString *query,
                                                    NMEventFilterLevel level);
