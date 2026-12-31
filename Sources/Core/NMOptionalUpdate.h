#pragma once
#import <Foundation/Foundation.h>

static NSString *const NMOptionalUpdateKey=@"NCMEnhance.SuppressOptionalAppUpdate";
static inline BOOL NMOptionalUpdateEnabled(void) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:NMOptionalUpdateKey];
    return [value isKindOfClass:NSNumber.class] && [value isEqualToNumber:@YES];
}
