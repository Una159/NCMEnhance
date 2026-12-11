#import "NMSettingsProbe.h"
#import "NMDiagnostics.h"

void NMSettingsProbeRecordView(UIView *view, NSString *event) {
    if (!view.window) return;
    NMDiagnosticLog(@"settings probe class=%@ event=%@ frame=%@ subviews=%lu",
                    NSStringFromClass(view.class), event,
                    NSStringFromCGRect(view.frame),
                    (unsigned long)view.subviews.count);
}
