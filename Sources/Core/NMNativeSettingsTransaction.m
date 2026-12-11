#import "NMNativeSettingsTransaction.h"
#import "NMRuntimeFingerprint.h"
#import "../Features/NMNativeSettingsProbe.h"
#import "NMEventStore.h"
#import <objc/runtime.h>
static char kNMCommittedEntryKey;
static dispatch_queue_t NMTxQueue(void){static dispatch_queue_t q;static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.una159.ncmenhance.settings-transaction",DISPATCH_QUEUE_SERIAL);});return q;}
static NSMutableArray *NMTxHistory(void){static NSMutableArray *a;static dispatch_once_t once;dispatch_once(&once,^{a=[NSMutableArray array];});return a;}
@interface NMNativeSettingsTransaction()
@property(nonatomic,weak,readwrite) UIViewController *host;@property(nonatomic,assign,readwrite) NMNativeSettingsTransactionState state;
@property(nonatomic,copy,readwrite) NSString *fingerprint;@property(nonatomic,copy,readwrite) NSString *transactionIdentifier;
@property(nonatomic,copy,readwrite) NSString *failureReason;@property(nonatomic,copy,readwrite) NSDictionary *beforeSnapshot;
@property(nonatomic,copy,readwrite) NSDictionary *afterSnapshot;@property(nonatomic,copy) void(^rollbackBlock)(void);
@end
@implementation NMNativeSettingsTransaction
- (instancetype)initWithHost:(UIViewController *)host{if((self=[super init])){_host=host;_state=NMNativeSettingsTransactionStateIdle;_fingerprint=NMRuntimeFingerprintIdentifier();_transactionIdentifier=NSUUID.UUID.UUIDString;}return self;}
- (BOOL)prepareWithError:(NSError **)error{
 if(!self.host||!self.host.viewIfLoaded.window){self.state=NMNativeSettingsTransactionStateRejected;self.failureReason=@"settings host is not visible";return NO;}
 if(NMNativeSettingsHostHasCommittedEntry(self.host)){self.state=NMNativeSettingsTransactionStateRejected;self.failureReason=@"entry already committed for this host";return NO;}
 if(!self.fingerprint.length){self.state=NMNativeSettingsTransactionStateRejected;self.failureReason=@"runtime fingerprint unavailable";return NO;}
 self.beforeSnapshot=[NMProbeNativeSettingsHost(self.host) dictionaryRepresentation]?:@{};self.state=NMNativeSettingsTransactionStatePrepared;return YES;
}
- (BOOL)commitUsingBlock:(BOOL(^)(NSError **))block rollbackBlock:(void(^)(void))rollback error:(NSError **)error{
 if(self.state!=NMNativeSettingsTransactionStatePrepared||!block){self.failureReason=@"transaction is not prepared";return NO;}
 self.rollbackBlock=[rollback copy];NSError *local=nil;BOOL ok=block(&local);
 if(!ok){self.failureReason=local.localizedDescription?:@"native mutation rejected";[self rollback];if(error)*error=local;return NO;}
 self.afterSnapshot=[NMProbeNativeSettingsHost(self.host) dictionaryRepresentation]?:@{};
 objc_setAssociatedObject(self.host,&kNMCommittedEntryKey,self.transactionIdentifier,OBJC_ASSOCIATION_COPY_NONATOMIC);
 self.state=NMNativeSettingsTransactionStateCommitted;
 dispatch_async(NMTxQueue(),^{[NMTxHistory() addObject:[self dictionaryRepresentation]];while(NMTxHistory().count>40)[NMTxHistory() removeObjectAtIndex:0];});
 NMEventRecord(NMEventLevelInfo,@"settings.transaction",@"native settings transaction committed",[self dictionaryRepresentation]);return YES;
}
- (void)rollback{if(self.rollbackBlock)self.rollbackBlock();self.state=NMNativeSettingsTransactionStateRolledBack;objc_setAssociatedObject(self.host,&kNMCommittedEntryKey,nil,OBJC_ASSOCIATION_ASSIGN);NMEventRecord(NMEventLevelWarning,@"settings.transaction",@"native settings transaction rolled back",[self dictionaryRepresentation]);}
- (NSDictionary *)dictionaryRepresentation{return @{@"id":self.transactionIdentifier?:@"",@"fingerprint":self.fingerprint?:@"",@"state":@(self.state),@"failureReason":self.failureReason?:@"",@"before":self.beforeSnapshot?:@{},@"after":self.afterSnapshot?:@{}};}
@end
BOOL NMNativeSettingsHostHasCommittedEntry(UIViewController *host){return host&&objc_getAssociatedObject(host,&kNMCommittedEntryKey)!=nil;}
NSDictionary *NMNativeSettingsTransactionSummary(void){__block NSArray *items;dispatch_sync(NMTxQueue(),^{items=[NMTxHistory() copy];});return @{@"count":@(items.count),@"recent":[[items reverseObjectEnumerator] allObjects]?:@[]};}
