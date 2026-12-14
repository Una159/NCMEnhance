#import <Foundation/Foundation.h>

// A query may contain multiple words. Every word must match at least one field.
FOUNDATION_EXPORT NSArray<NSString *> *NMSettingsSearchTerms(NSString *query);
FOUNDATION_EXPORT BOOL NMSettingsSearchMatches(NSArray<NSString *> *terms, NSArray<NSString *> *fields);
