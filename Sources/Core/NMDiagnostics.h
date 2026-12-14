#import <Foundation/Foundation.h>

FOUNDATION_EXPORT void NMDiagnosticLog(NSString *format, ...) NS_FORMAT_FUNCTION(1,2);

FOUNDATION_EXPORT NSString *NMDiagnosticReadLog(void);
