#import "NMSettingsModelConstructionContract.h"
#import "NMRuntimeIntrospection.h"
#import <objc/runtime.h>
@interface NMSettingsModelConstructionContract() @property(nonatomic,copy,readwrite)NSString *modelClass;@property(nonatomic,copy,readwrite)NSArray *initializers;@property(nonatomic,copy,readwrite)NSArray *actionMembers;@property(nonatomic,copy,readwrite)NSArray *titleMembers;@property(nonatomic,copy,readwrite)NSArray *identifierMembers;@property(nonatomic,assign,readwrite)NMSettingsModelConstructionState state;@property(nonatomic,copy,readwrite)NSArray *blockers;@end
@implementation NMSettingsModelConstructionContract
- (NSDictionary *)dictionaryRepresentation{return @{@"modelClass":self.modelClass?:@"",@"initializers":self.initializers?:@[],@"actionMembers":self.actionMembers?:@[],@"titleMembers":self.titleMembers?:@[],@"identifierMembers":self.identifierMembers?:@[],@"state":@(self.state),@"blockers":self.blockers?:@[]};}
@end
static BOOL NMHasAny(NSString *s,NSArray *tokens){NSString *l=s.lowercaseString;for(NSString *t in tokens)if([l containsString:t])return YES;return NO;}
static NSDictionary *NMMember(NSString *kind,NSString *name,NSString *encoding){return @{@"kind":kind?:@"",@"name":name?:@"",@"encoding":encoding?:@""};}
NMSettingsModelConstructionContract *NMResolveSettingsModelConstructionContract(NSString *name){
 NMSettingsModelConstructionContract *c=[NMSettingsModelConstructionContract new];c.modelClass=name?:@"";NSMutableArray *inits=[NSMutableArray array],*actions=[NSMutableArray array],*titles=[NSMutableArray array],*ids=[NSMutableArray array],*b=[NSMutableArray array];Class cls=NSClassFromString(name);
 if(!cls){c.state=NMSettingsModelConstructionStateUnavailable;c.blockers=@[@"model runtime class unavailable"];c.initializers=@[];c.actionMembers=@[];c.titleMembers=@[];c.identifierMembers=@[];return c;}
 NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:NSStringFromClass(cls)];
 for(NMRuntimeMethodInfo *method in info.instanceMethods){NSString *s=method.selectorName?:@"";if([s hasPrefix:@"init"])[inits addObject:NMMember(@"method",s,method.typeEncoding)];if(NMHasAny(s,@[@"action",@"handler",@"click",@"tap",@"select"]))[actions addObject:NMMember(@"method",s,method.typeEncoding)];if(NMHasAny(s,@[@"title",@"text",@"name"]))[titles addObject:NMMember(@"method",s,method.typeEncoding)];if(NMHasAny(s,@[@"identifier",@"id"]))[ids addObject:NMMember(@"method",s,method.typeEncoding)];}
 for(NSString *p in info.properties){if(NMHasAny(p,@[@"action",@"handler",@"click",@"tap",@"select"]))[actions addObject:NMMember(@"property",p,@"")];if(NMHasAny(p,@[@"title",@"text",@"name"]))[titles addObject:NMMember(@"property",p,@"")];if(NMHasAny(p,@[@"identifier",@"id"]))[ids addObject:NMMember(@"property",p,@"")];}
 c.initializers=inits;c.actionMembers=actions;c.titleMembers=titles;c.identifierMembers=ids;
 if(!inits.count)[b addObject:@"no initializer observed"];if(!titles.count)[b addObject:@"no title/text semantic member observed"];if(!actions.count)[b addObject:@"no action/handler semantic member observed"];[b addObject:@"exact initializer argument semantics require device evidence before model construction"];
 c.blockers=b;c.state=b.count==1?NMSettingsModelConstructionStateObserved:NMSettingsModelConstructionStateBlocked;return c;
}
NSDictionary *NMSettingsArrowModelConstructionSnapshot(void){for(NSString *name in @[@"SettingArrowCellModel",@"SettingArrowCellModelStruct"]){if(NSClassFromString(name))return [NMResolveSettingsModelConstructionContract(name) dictionaryRepresentation];}return @{@"state":@(NMSettingsModelConstructionStateUnavailable),@"blockers":@[@"arrow settings model unavailable"]};}
