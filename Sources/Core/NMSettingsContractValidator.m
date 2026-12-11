#import "NMSettingsContractValidator.h"
#import "NMSettingsContractAnalyzer.h"
#import <objc/runtime.h>

@interface NMSettingsMethodValidation ()
@property(nonatomic,copy,readwrite) NSString *className;
@property(nonatomic,copy,readwrite) NSString *selectorName;
@property(nonatomic,copy,readwrite) NSString *typeEncoding;
@property(nonatomic,assign,readwrite) NSUInteger argumentCount;
@property(nonatomic,assign,readwrite) NMSettingsInvocationShape invocationShape;
@property(nonatomic,assign,readwrite) NMSettingsValidationState state;
@property(nonatomic,assign,readwrite) BOOL objectReturnType;
@property(nonatomic,assign,readwrite) BOOL objectArgumentsOnly;
@property(nonatomic,assign,readwrite) BOOL swiftRuntimeClass;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@end

@implementation NMSettingsMethodValidation
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"className": self.className ?: @"",
        @"selector": self.selectorName ?: @"",
        @"typeEncoding": self.typeEncoding ?: @"",
        @"argumentCount": @(self.argumentCount),
        @"invocationShape": NMSettingsInvocationShapeTitle(self.invocationShape),
        @"state": NMSettingsValidationStateTitle(self.state),
        @"objectReturnType": @(self.objectReturnType),
        @"objectArgumentsOnly": @(self.objectArgumentsOnly),
        @"swiftRuntimeClass": @(self.swiftRuntimeClass),
        @"blockers": self.blockers ?: @[]
    };
}
@end

@interface NMSettingsContractValidationResult ()
@property(nonatomic,copy,readwrite) NSString *role;
@property(nonatomic,copy,readwrite) NSString *className;
@property(nonatomic,assign,readwrite) BOOL available;
@property(nonatomic,assign,readwrite) BOOL safeToObserve;
@property(nonatomic,assign,readwrite) BOOL safeToInvoke;
@property(nonatomic,copy,readwrite) NSArray<NMSettingsMethodValidation *> *initializers;
@property(nonatomic,copy,readwrite) NSArray<NMSettingsMethodValidation *> *configurationMethods;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@end

@implementation NMSettingsContractValidationResult
- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *initializers=[NSMutableArray array];
    for(NMSettingsMethodValidation *item in self.initializers) {
        [initializers addObject:[item dictionaryRepresentation]];
    }
    NSMutableArray *configuration=[NSMutableArray array];
    for(NMSettingsMethodValidation *item in self.configurationMethods) {
        [configuration addObject:[item dictionaryRepresentation]];
    }
    return @{
        @"role": self.role ?: @"",
        @"className": self.className ?: @"",
        @"available": @(self.available),
        @"safeToObserve": @(self.safeToObserve),
        @"safeToInvoke": @(self.safeToInvoke),
        @"initializers": initializers,
        @"configurationMethods": configuration,
        @"blockers": self.blockers ?: @[]
    };
}
@end

static BOOL NMEncodingIsObject(const char *encoding) {
    if(!encoding || !encoding[0]) return NO;
    while(strchr("rnNoORV",encoding[0])) encoding++;
    return encoding[0]=='@' || encoding[0]=='#';
}

static BOOL NMEncodingIsVoid(const char *encoding) {
    if(!encoding || !encoding[0]) return NO;
    while(strchr("rnNoORV",encoding[0])) encoding++;
    return encoding[0]=='v';
}

static BOOL NMClassNameLooksSwift(NSString *name) {
    if(!name.length) return NO;
    return [name hasPrefix:@"_TtC"] || [name containsString:@"."] ||
           [name hasPrefix:@"_TtGC"] || [name hasPrefix:@"_TtP"];
}

static Method NMFindInstanceMethod(Class cls, NSString *selectorName) {
    if(!cls || !selectorName.length) return NULL;
    return class_getInstanceMethod(cls,NSSelectorFromString(selectorName));
}

static NSArray<NSString *> *NMMethodArgumentEncodings(Method method) {
    if(!method) return @[];
    unsigned int count=method_getNumberOfArguments(method);
    NSMutableArray *result=[NSMutableArray array];
    for(unsigned int index=2; index<count; index++) {
        char *argument=method_copyArgumentType(method,index);
        NSString *value=argument ? [NSString stringWithUTF8String:argument] : @"";
        if(argument) free(argument);
        [result addObject:value ?: @""];
    }
    return result;
}

static NMSettingsInvocationShape NMInvocationShapeForArguments(NSArray<NSString *> *arguments) {
    if(arguments.count==0) return NMSettingsInvocationShapeNoArguments;
    BOOL allObjects=YES;
    for(NSString *encoding in arguments) {
        if(!NMEncodingIsObject(encoding.UTF8String)) {
            allObjects=NO;
            break;
        }
    }
    if(!allObjects) return NMSettingsInvocationShapePrimitiveOrMixedArguments;
    if(arguments.count==1) return NMSettingsInvocationShapeOneObjectArgument;
    if(arguments.count==2) return NMSettingsInvocationShapeTwoObjectArguments;
    return NMSettingsInvocationShapePrimitiveOrMixedArguments;
}

NMSettingsMethodValidation *NMValidateSettingsMethod(
    NMRuntimeClassInfo *classInfo,
    NMRuntimeMethodInfo *methodInfo
) {
    NMSettingsMethodValidation *result=[NMSettingsMethodValidation new];
    result.className=classInfo.resolvedName ?: classInfo.requestedName ?: @"";
    result.selectorName=methodInfo.selectorName ?: @"";
    result.typeEncoding=methodInfo.typeEncoding ?: @"";
    result.swiftRuntimeClass=NMClassNameLooksSwift(result.className);

    NSMutableArray *blockers=[NSMutableArray array];
    Class cls=result.className.length ? NSClassFromString(result.className) : Nil;
    Method method=NMFindInstanceMethod(cls,result.selectorName);
    if(!cls) {
        result.state=NMSettingsValidationStateMissing;
        [blockers addObject:@"runtime class unavailable"];
    } else if(!method) {
        result.state=NMSettingsValidationStateMissing;
        [blockers addObject:@"selector is not present on resolved class"];
    } else {
        NSArray<NSString *> *arguments=NMMethodArgumentEncodings(method);
        result.argumentCount=arguments.count;
        result.invocationShape=NMInvocationShapeForArguments(arguments);

        char *returnType=method_copyReturnType(method);
        result.objectReturnType=NMEncodingIsObject(returnType);
        BOOL voidReturn=NMEncodingIsVoid(returnType);
        if(returnType) free(returnType);

        BOOL objectArgumentsOnly=YES;
        for(NSString *encoding in arguments) {
            if(!NMEncodingIsObject(encoding.UTF8String)) {
                objectArgumentsOnly=NO;
                break;
            }
        }
        result.objectArgumentsOnly=objectArgumentsOnly;

        BOOL initializer=[result.selectorName hasPrefix:@"init"];
        if(initializer && !result.objectReturnType) {
            [blockers addObject:@"initializer does not expose an Objective-C object return"];
        }
        if(!initializer && !result.objectReturnType && !voidReturn) {
            [blockers addObject:@"method uses a non-object non-void return ABI"];
        }
        if(arguments.count>2) {
            [blockers addObject:@"more than two explicit arguments require a verified invocation contract"];
        }
        if(arguments.count && !objectArgumentsOnly) {
            [blockers addObject:@"primitive or mixed arguments require exact ABI verification"];
        }
        if(result.swiftRuntimeClass) {
            [blockers addObject:@"Swift runtime class requires ownership and model-layout verification"];
        }

        if(blockers.count) {
            result.state=NMSettingsValidationStateBlocked;
        } else if(methodInfo.typeEncoding.length) {
            result.state=NMSettingsValidationStateCompatible;
        } else {
            result.state=NMSettingsValidationStateObserved;
        }
    }
    result.blockers=blockers;
    return result;
}

static NSArray<NSString *> *NMCandidatesForRole(NSString *role) {
    if([role isEqualToString:@"controller"]) return NMRuntimeClassCandidatesForSettings();
    if([role isEqualToString:@"arrowCell"]) return NMRuntimeClassCandidatesForSettingsCell();
    if([role isEqualToString:@"frameView"]) return NMRuntimeClassCandidatesForSettingsFrame();
    return @[];
}

static BOOL NMSelectorLooksLikeInitializer(NSString *selector) {
    return [selector hasPrefix:@"init"];
}

static BOOL NMSelectorLooksLikeConfiguration(NSString *selector) {
    NSString *lower=selector.lowercaseString;
    NSArray *tokens=@[
        @"model", @"config", @"title", @"text", @"section",
        @"cell", @"brick", @"reload", @"update", @"action", @"handler"
    ];
    for(NSString *token in tokens) {
        if([lower containsString:token]) return YES;
    }
    return NO;
}

NMSettingsContractValidationResult *NMValidateSettingsContractRole(NSString *role) {
    NMSettingsContractValidationResult *result=[NMSettingsContractValidationResult new];
    result.role=role ?: @"";
    NSArray<NSString *> *candidates=NMCandidatesForRole(role);
    Class resolved=NMRuntimeResolveFirstClass(candidates);
    result.available=resolved!=Nil;
    result.className=resolved ? NSStringFromClass(resolved) : @"";

    NSMutableArray *blockers=[NSMutableArray array];
    NSMutableArray *initializers=[NSMutableArray array];
    NSMutableArray *configuration=[NSMutableArray array];

    if(!resolved) {
        [blockers addObject:@"no runtime candidate resolved"];
        result.safeToObserve=NO;
        result.safeToInvoke=NO;
        result.initializers=@[];
        result.configurationMethods=@[];
        result.blockers=blockers;
        return result;
    }

    NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:result.className];
    for(NMRuntimeMethodInfo *method in info.instanceMethods) {
        if(NMSelectorLooksLikeInitializer(method.selectorName)) {
            [initializers addObject:NMValidateSettingsMethod(info,method)];
        }
        if(NMSelectorLooksLikeConfiguration(method.selectorName)) {
            [configuration addObject:NMValidateSettingsMethod(info,method)];
        }
    }

    result.initializers=initializers;
    result.configurationMethods=configuration;
    result.safeToObserve=YES;

    if([role isEqualToString:@"controller"]) {
        [blockers addObject:@"settings controller is identification-only and must not be constructed by the tweak"];
    }
    if(!initializers.count && ![role isEqualToString:@"controller"]) {
        [blockers addObject:@"no initializer candidate observed"];
    }
    if(!configuration.count && ![role isEqualToString:@"controller"]) {
        [blockers addObject:@"no configuration candidate observed"];
    }

    NSUInteger compatibleInitializers=0;
    NSUInteger compatibleConfiguration=0;
    for(NMSettingsMethodValidation *item in initializers) {
        if(item.state==NMSettingsValidationStateCompatible) compatibleInitializers++;
    }
    for(NMSettingsMethodValidation *item in configuration) {
        if(item.state==NMSettingsValidationStateCompatible) compatibleConfiguration++;
    }

    BOOL swiftClass=NMClassNameLooksSwift(result.className);
    if(swiftClass) {
        [blockers addObject:@"Swift class detected; Objective-C type encoding alone is insufficient for safe construction"];
    }

    result.safeToInvoke=
        ![role isEqualToString:@"controller"] &&
        !swiftClass &&
        compatibleInitializers>0 &&
        compatibleConfiguration>0 &&
        blockers.count==0;

    if(!result.safeToInvoke && ![role isEqualToString:@"controller"]) {
        [blockers addObject:@"native invocation remains gated until device evidence confirms model and ownership semantics"];
    }

    result.blockers=blockers;
    return result;
}

NSArray<NMSettingsContractValidationResult *> *NMValidateAllSettingsContracts(void) {
    return @[
        NMValidateSettingsContractRole(@"controller"),
        NMValidateSettingsContractRole(@"arrowCell"),
        NMValidateSettingsContractRole(@"frameView")
    ];
}

NSDictionary *NMSettingsContractValidationSnapshot(void) {
    NSMutableArray *items=[NSMutableArray array];
    NSUInteger available=0;
    NSUInteger observable=0;
    NSUInteger invokable=0;
    NSUInteger blockedMethods=0;

    for(NMSettingsContractValidationResult *result in NMValidateAllSettingsContracts()) {
        [items addObject:[result dictionaryRepresentation]];
        if(result.available) available++;
        if(result.safeToObserve) observable++;
        if(result.safeToInvoke) invokable++;

        for(NMSettingsMethodValidation *method in result.initializers) {
            if(method.state==NMSettingsValidationStateBlocked) blockedMethods++;
        }
        for(NMSettingsMethodValidation *method in result.configurationMethods) {
            if(method.state==NMSettingsValidationStateBlocked) blockedMethods++;
        }
    }

    return @{
        @"results": items,
        @"summary": @{
            @"availableRoles": @(available),
            @"observableRoles": @(observable),
            @"invokableRoles": @(invokable),
            @"blockedMethods": @(blockedMethods),
            @"nativeMutationEnabled": @NO
        }
    };
}

NSString *NMSettingsInvocationShapeTitle(NMSettingsInvocationShape shape) {
    switch(shape) {
        case NMSettingsInvocationShapeNoArguments: return @"no-arguments";
        case NMSettingsInvocationShapeOneObjectArgument: return @"one-object";
        case NMSettingsInvocationShapeTwoObjectArguments: return @"two-objects";
        case NMSettingsInvocationShapePrimitiveOrMixedArguments: return @"primitive-or-mixed";
        case NMSettingsInvocationShapeUnknown: return @"unknown";
    }
    return @"unknown";
}

NSString *NMSettingsValidationStateTitle(NMSettingsValidationState state) {
    switch(state) {
        case NMSettingsValidationStateMissing: return @"missing";
        case NMSettingsValidationStateObserved: return @"observed";
        case NMSettingsValidationStateCompatible: return @"compatible";
        case NMSettingsValidationStateBlocked: return @"blocked";
    }
    return @"unknown";
}
