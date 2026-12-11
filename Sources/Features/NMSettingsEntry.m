#import "NMSettingsEntry.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import <objc/runtime.h>

static char kNMSettingsEntryInstalledKey;

static void NMOpenSettings(UIViewController *host){
    NMEnhanceSettingsController *controller=[[NMEnhanceSettingsController alloc]initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation=host.navigationController;
    if(navigation){[navigation pushViewController:controller animated:YES];return;}
    [host presentViewController:[[UINavigationController alloc]initWithRootViewController:controller] animated:YES completion:nil];
}

void NMSettingsEntryAttach(UIViewController *host){
    if(!host||!host.view.window||objc_getAssociatedObject(host,&kNMSettingsEntryInstalledKey))return;
    objc_setAssociatedObject(host,&kNMSettingsEntryInstalledKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMDiagnosticLog(@"BNUser settings host ready class=%@; awaiting verified native model insertion",NSStringFromClass(host.class));
}
