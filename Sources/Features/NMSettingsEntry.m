#import "NMSettingsEntry.h"
#import "NMSettingsHostAdapter.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"

void NMSettingsEntryOpen(UIViewController *host) {
    if (!host) return;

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

    NMSettingsHostAdapter *adapter = [NMSettingsHostAdapter adapterForHost:host];
    if (![adapter isSupportedHost] || [adapter isAttached]) return;

    [adapter markAttached];
    NMDiagnosticLog(@"settings host attached class=%@ details=%@",
                    NSStringFromClass(host.class),
                    [adapter diagnosticDictionary]);

    // Native SettingArrowCell insertion is intentionally kept separate from
    // host discovery. We only mark a verified host here; the model bridge can
    // be enabled once its initializer/section assembly contract is confirmed.
}
