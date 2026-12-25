#import <Foundation/Foundation.h>

// Producers only append to a bounded memory buffer. Explicit reads wait for
// earlier records; call these from the export worker, never during scrolling.
FOUNDATION_EXPORT void NMDiagnosticLog(NSString *format, ...) NS_FORMAT_FUNCTION(1,2);
FOUNDATION_EXPORT NSString *NMDiagnosticReadLog(void);
FOUNDATION_EXPORT NSDictionary<NSString *,NSNumber *> *NMDiagnosticLogStatistics(void);

FOUNDATION_EXPORT NSString *NMDiagnosticLogPath(void);
FOUNDATION_EXPORT NSString *NMDiagnosticExportDirectory(void);

// Snapshot UI-backed collections before handing them to the file worker.
FOUNDATION_EXPORT NSDictionary *NMDiagnosticDetachedJSON(NSDictionary *source);
FOUNDATION_EXPORT NSURL *NMDiagnosticWriteJSONFile(NSDictionary *snapshot, BOOL verification, NSError **error);
FOUNDATION_EXPORT NSURL *NMDiagnosticWriteTextFile(NSString *summary, NSError **error);
// One attachment containing both complete JSON payloads, the readable
// summary and the bounded runtime log. Inputs must be detached on main.
FOUNDATION_EXPORT NSURL *NMDiagnosticWriteFullReport(NSString *summary, NSDictionary *snapshot,
                                                    NSDictionary *verification, NSError **error);
FOUNDATION_EXPORT NSURL *NMDiagnosticWriteConfigurationFile(NSData *encoded, NSError **error);
