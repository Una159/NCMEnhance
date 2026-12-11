#import "NMSettingsEntry.h"
#import "NMSettingsHostAdapter.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMHostLifecycleMonitor.h"
#import "../Core/NMEventStore.h"
#import "NMNativeSettingsEvidenceCollector.h"

void NMSettingsEntryOpen(UIViewController *host) {
    if (!host) return;
    NMHostLifecycleRecord(host, @"openEnhanceSettings");
    NMEnhanceSettingsController *controller =
        [[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation = host.navigationController;
    if (navigation) {
        [navigation pushViewController:controller animated:YES];
        return;
    }
    UINavigationController *wrapper =
        [[UINavigationController alloc] initWithRootViewController:controller];
    wrapper.modalPresentationStyle = UIModalPresentationPageSheet;
    [host presentViewController:wrapper animated:YES completion:nil];
}

void NMSettingsEntryAttach(UIViewController *host) {
    if (!host || !host.viewIfLoaded.window) return;
    NMHostLifecycleRecord(host, @"settingsHostVisible");

    NMSettingsHostAdapter *adapter = [NMSettingsHostAdapter adapterForHost:host];
    if (![adapter isSupportedHost]) {
        NMEventRecord(NMEventLevelWarning, @"settings.host", @"unsupported settings host",
                      @{@"class": NSStringFromClass(host.class)});
        return;
    }

    if (![adapter isAttached]) {
        [adapter markAttached];
        NMDiagnosticLog(@"settings host attached class=%@ details=%@",
                        NSStringFromClass(host.class),
                        [adapter diagnosticDictionary]);
    }

    if (!adapter.lastProbeResult) {
        [adapter probeNativeSettings];
    }
    [[NMNativeSettingsEvidenceCollector sharedCollector] observeSettingsHost:host];
}
