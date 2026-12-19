import 'package:remyza/core/interfaces/i_billing_repository.dart';
import 'package:remyza/data/models/billing_models.dart';
import 'package:remyza/data/models/message_model.dart';
import 'package:remyza/data/models/paginated.dart';

import '../helpers/fixtures.dart';

/// In-memory billing backend driven by the §13 fixtures.
class MockBillingRepository implements IBillingRepository {
  MockBillingRepository({BillingCatalog? catalog, WalletModel? wallet})
    : catalog = catalog ?? BillingCatalog.fromJson(billingFixtureData('catalog')),
      wallet = wallet ?? WalletModel.fromJson(billingFixtureData('wallet'));

  BillingCatalog catalog;
  WalletModel wallet;
  Object? walletError;

  /// Decides each verify answer; defaults to "granted 250 credits".
  VerifyResult Function(VerifyPurchaseRequest request)? onVerify;
  Object? verifyThrows;
  SyncResult Function(List<VerifyPurchaseRequest> items)? onSync;

  final List<VerifyPurchaseRequest> verifyCalls = [];
  final List<List<VerifyPurchaseRequest>> syncCalls = [];
  int walletCalls = 0;
  int catalogCalls = 0;
  int demoStarts = 0;
  final List<String> demoSends = [];
  Object? demoError;

  static VerifyResult granted({
    int credits = 250,
    String kind = 'credit_pack',
    bool storeFinalized = false,
    WalletModel? wallet,
  }) => VerifyResult(
    outcome: VerifyOutcome.finished,
    code: BillingCodes.granted,
    state: BillingCodes.granted,
    kind: kind,
    creditsGranted: credits,
    finishTransaction: true,
    storeFinalized: storeFinalized,
    wallet: wallet,
  );

  @override
  Future<BillingCatalog> getCatalog() async {
    catalogCalls++;
    return catalog;
  }

  @override
  Future<WalletModel> getWallet() async {
    walletCalls++;
    if (walletError != null) throw walletError!;
    return wallet;
  }

  @override
  Future<Paginated<CreditTransactionModel>> getTransactions({int page = 1}) async =>
      Paginated.fromJson(billingFixture('transactions'), CreditTransactionModel.fromJson);

  @override
  Future<UsageSummaryModel> getUsage({String period = 'current'}) async =>
      UsageSummaryModel.fromJson(billingFixtureData('usage'));

  @override
  Future<SubscriptionStatusModel> getSubscription() async =>
      wallet.subscription ?? SubscriptionStatusModel.none;

  @override
  Future<CreditEstimate> estimate({
    required String text,
    required String channel,
    bool hasMedia = false,
    String? to,
  }) async => const CreditEstimate(channel: 'sms', encoding: 'GSM-7', segments: 1, credits: 1);

  @override
  Future<VerifyResult> verifyPurchase(VerifyPurchaseRequest request) async {
    verifyCalls.add(request);
    if (verifyThrows != null) throw verifyThrows!;
    return (onVerify ?? (_) => granted())(request);
  }

  @override
  Future<SyncResult> syncPurchases(
    String platform,
    List<VerifyPurchaseRequest> items, {
    String source = 'restore',
  }) async {
    syncCalls.add(items);
    if (onSync != null) return onSync!(items);
    return SyncResult(results: [for (final i in items) (onVerify ?? (_) => granted())(i)]);
  }

  @override
  Future<DemoStartResult> startDemo() async {
    demoStarts++;
    if (demoError != null) throw demoError!;
    return DemoStartResult.fromJson(billingFixtureData('demo_start'));
  }

  @override
  Future<DemoSendResult> sendDemoMessage(String text, {required String idempotencyKey}) async {
    demoSends.add(text);
    if (demoError != null) throw demoError!;
    return DemoSendResult(
      message: MessageModel(
        id: 'demo_${demoSends.length}',
        text: text,
        time: 'now',
        isMe: true,
        createdAt: DateTime.now(),
      ),
      creditsCharged: 1,
    );
  }
}
