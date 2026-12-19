import '../../data/models/billing_models.dart';
import '../../data/models/paginated.dart';

/// Credits, subscription and store-purchase verification
/// (backend iap plan §9 and §13).
abstract class IBillingRepository {
  Future<BillingCatalog> getCatalog();
  Future<WalletModel> getWallet();
  Future<Paginated<CreditTransactionModel>> getTransactions({int page = 1});

  /// [period] is `current` or `previous`.
  Future<UsageSummaryModel> getUsage({String period = 'current'});
  Future<SubscriptionStatusModel> getSubscription();
  Future<CreditEstimate> estimate({
    required String text,
    required String channel,
    bool hasMedia = false,
    String? to,
  });

  /// Never throws for 202/409/422/503/timeout/offline: those map to a
  /// [VerifyResult.outcome]. Rethrows 401 (session gone → park the purchase).
  Future<VerifyResult> verifyPurchase(VerifyPurchaseRequest request);

  /// Batch verify (≤ 50 items). Same error mapping as [verifyPurchase]; on
  /// a retryable failure every item comes back as [VerifyOutcome.retry].
  Future<SyncResult> syncPurchases(
    String platform,
    List<VerifyPurchaseRequest> items, {
    String source = 'restore',
  });

  Future<DemoStartResult> startDemo();
  Future<DemoSendResult> sendDemoMessage(String text, {required String idempotencyKey});
}
