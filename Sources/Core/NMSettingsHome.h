#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger,NMSettingsHomeAction) {
    NMSettingsHomeActionExperience,
    NMSettingsHomeActionInterface,
    NMSettingsHomeActionDiagnostics,
    NMSettingsHomeActionExport,
    NMSettingsHomeActionImport,
    NMSettingsHomeActionReset,
    NMSettingsHomeActionUndo,
};

@interface NMSettingsHomeItem : NSObject
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *symbol;
@property(nonatomic,copy,readonly) NSString *detail;
@property(nonatomic,assign,readonly) NMSettingsHomeAction action;
@end

FOUNDATION_EXPORT NSArray<NSString *> *NMSettingsHomeSectionTitles(void);
FOUNDATION_EXPORT NSArray<NSArray<NMSettingsHomeItem *> *> *NMSettingsHomeSections(void);
FOUNDATION_EXPORT NMSettingsHomeItem *NMSettingsHomeItemAt(NSInteger section, NSInteger row);
