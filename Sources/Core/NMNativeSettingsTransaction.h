#import <UIKit/UIKit.h>
typedef NS_ENUM(NSUInteger,NMNativeSettingsTransactionState){NMNativeSettingsTransactionStateIdle=0,NMNativeSettingsTransactionStatePrepared,NMNativeSettingsTransactionStateCommitted,NMNativeSettingsTransactionStateRolledBack,NMNativeSettingsTransactionStateRejected};
@interface NMNativeSettingsTransaction:NSObject
@property(nonatomic,weak,readonly) UIViewController *host;
@property(nonatomic,assign,readonly) NMNativeSettingsTransactionState state;
@property(nonatomic,copy,readonly) NSString *fingerprint;
@property(nonatomic,copy,readonly) NSString *transactionIdentifier;
@property(nonatomic,copy,readonly) NSString *failureReason;
@property(nonatomic,copy,readonly) NSDictionary *beforeSnapshot;
@property(nonatomic,copy,readonly) NSDictionary *afterSnapshot;
- (instancetype)initWithHost:(UIViewController *)host;
- (BOOL)prepareWithError:(NSError **)error;
- (BOOL)commitUsingBlock:(BOOL (^)(NSError **error))block rollbackBlock:(void (^)(void))rollback error:(NSError **)error;
- (void)rollback;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT BOOL NMNativeSettingsHostHasCommittedEntry(UIViewController *host);
FOUNDATION_EXPORT NSDictionary *NMNativeSettingsTransactionSummary(void);
