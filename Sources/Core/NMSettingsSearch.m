#import "NMSettingsSearch.h"

NSArray<NSString *> *NMSettingsSearchTerms(NSString *query) {
    NSArray<NSString *> *parts=[(query ?: @"") componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSString *> *terms=[NSMutableArray array];
    for (NSString *part in parts) if (part.length) [terms addObject:part];
    return [terms copy];
}

BOOL NMSettingsSearchMatches(NSArray<NSString *> *terms, NSArray<NSString *> *fields) {
    for (NSString *term in terms) {
        BOOL found=NO;
        for (NSString *field in fields) {
            if ([field rangeOfString:term options:(NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch)].location!=NSNotFound) {
                found=YES;
                break;
            }
        }
        if (!found) return NO;
    }
    return YES;
}
