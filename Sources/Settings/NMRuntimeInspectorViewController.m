#import "NMRuntimeInspectorViewController.h"
#import "../Core/NMRuntimeIntrospection.h"
#import "../Core/NMCompatibilityMatrix.h"

@interface NMRuntimeInspectorViewController ()
@property(nonatomic,copy) NSArray<NMCapability *> *capabilities;
@end

@implementation NMRuntimeInspectorViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Runtime 能力";
    self.capabilities = NMCompatibilityCapabilities();
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.capabilities.count;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NMCapability *capability = self.capabilities[section];
    return MAX((NSInteger)capability.runtimeClasses.count, 1);
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NMCapability *capability = self.capabilities[section];
    return [NSString stringWithFormat:@"%@ · %@", capability.title, NMCapabilityStateTitle(capability.state)];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.capabilities[section].detail;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"NMRuntimeCapabilityCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    NMCapability *capability = self.capabilities[indexPath.section];
    if (capability.runtimeClasses.count == 0) {
        cell.textLabel.text = capability.identifier;
        cell.detailTextLabel.text = @"内部能力";
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }
    NSString *name = capability.runtimeClasses[indexPath.row];
    NMRuntimeClassInfo *info = [NMRuntimeClassInfo inspectClassNamed:name];
    cell.textLabel.text = name;
    cell.detailTextLabel.text = info.available
        ? [NSString stringWithFormat:@"%lu methods · %lu properties · %lu ivars",
           (unsigned long)info.instanceMethods.count,
           (unsigned long)info.properties.count,
           (unsigned long)info.ivars.count]
        : @"未加载";
    cell.accessoryType = info.available ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NMCapability *capability = self.capabilities[indexPath.section];
    if (capability.runtimeClasses.count == 0) return;
    NMRuntimeClassInfo *info = [NMRuntimeClassInfo inspectClassNamed:capability.runtimeClasses[indexPath.row]];
    if (!info.available) return;

    NSMutableString *message = [NSMutableString string];
    [message appendFormat:@"Class: %@\n", info.resolvedName];
    [message appendFormat:@"Methods: %lu\n", (unsigned long)info.instanceMethods.count];
    [message appendFormat:@"Properties: %lu\n", (unsigned long)info.properties.count];
    [message appendFormat:@"Ivars: %lu\n\n", (unsigned long)info.ivars.count];
    NSUInteger limit = MIN((NSUInteger)12, info.instanceMethods.count);
    for (NSUInteger i = 0; i < limit; i++) {
        NMRuntimeMethodInfo *method = info.instanceMethods[i];
        [message appendFormat:@"%@\n", method.selectorName];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Runtime"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
