#import "NMSettingsEntry.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import <objc/runtime.h>

static char kNMSettingsEntryInstalledKey;

void NMSettingsEntryOpen(UIViewController *host){
    if(!host)return;
    NMEnhanceSettingsController *controller=[[NMEnhanceSettingsController alloc]initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation=host.navigationController;
    if(navigation){[navigation pushViewController:controller animated:YES];return;}
    UINavigationController *wrapper=[[UINavigationController alloc]initWithRootViewController:controller];
    [host presentViewController:wrapper animated:YES completion:nil];
}

void NMSettingsEntryAttach(UIViewController *host){
    if(!host||!host.view.window||objc_getAssociatedObject(host,&kNMSettingsEntryInstalledKey))return;
    objc_setAssociatedObject(host,&kNMSettingsEntryInstalledKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMDiagnosticLog(@"BNUser settings host ready class=%@; native entry bridge pending",NSStringFromClass(host.class));
}
