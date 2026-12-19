import '../../core/constants/api_endpoints.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/interfaces/i_billing_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/billing_models.dart';
import '../models/message_model.dart';
import '../models/paginated.dart';

class BillingRepositoryImpl implements IBillingRepository {
  final ApiClient _api;

  BillingRepositoryImpl(this._api);

  /// Store verification can wait on Apple/Google; a timeout means "retry",
  /// never "failed".
  static const verifyTimeout = Duration(seconds: 60);
  static const maxSyncItems = 50;

  @override
  Future<BillingCatalog> getCatalog() async => BillingCatalog.fromJson(
    _map(ApiClient.unwrap(await _api.get(ApiEndpoints.billingCatalog))),
  );

  @override
  Future<WalletModel> getWallet() async => WalletModel.fromJson(
    _map(ApiClient.unwrap(await _api.get(ApiEndpoints.billingWallet))),
  );

  @override
  Future<Paginated<CreditTransactionModel>> getTransactions({
    int page = 1,
  }) async {
    final body = await _api.get(
      ApiEndpoints.billingTransactions,
      query: {'page': page, 'page_size': 20},
    );
    return Paginated.fromJson(
      ApiClient.unwrap(body),
      CreditTransactionModel.fromJson,
    );
  }

  @override
  Future<UsageSummaryModel> getUsage({String period = 'current'}) async {
    final body = await _api.get(
      ApiEndpoints.billingUsage,
      query: {'period': period},
    );
    return UsageSummaryModel.fromJson(_map(ApiClient.unwrap(body)));
  }

  @override
  Future<SubscriptionStatusModel> getSubscription() async =>
      SubscriptionStatusModel.fromJson(
        _map(
          ApiClient.unwrap(await _api.get(ApiEndpoints.billingSubscription)),
        ),
      );

  @override
  Future<CreditEstimate> estimate({
    required String text,
    required String channel,
    bool hasMedia = false,
    String? to,
  }) async {
    final body = await _api.post(
      ApiEndpoints.billingEstimate,
      body: {
        'text': text,
        'channel': channel,
        'has_media': hasMedia,
        'to': ?to,
      },
    );
    return CreditEstimate.fromJson(_map(ApiClient.unwrap(body)));
  }

  @override
  Future<VerifyResult> verifyPurchase(VerifyPurchaseRequest request) async {
    try {
      final body = await _api.post(
        ApiEndpoints.billingVerify,
        body: request.toJson(),
        timeout: verifyTimeout,
      );
      final json = _map(body);
      return VerifyResult.fromJson(json, outcome: _successOutcome(json));
    } on ApiException catch (e) {
      return _fromError(e);
    }
  }

  @override
  Future<SyncResult> syncPurchases(
    String platform,
    List<VerifyPurchaseRequest> items, {
    String source = 'restore',
  }) async {
    if (items.isEmpty) return const SyncResult(results: []);
    final batch = items.take(maxSyncItems).toList();
    try {
      final body = await _api.post(
        ApiEndpoints.billingSync,
        body: {
          'platform': platform,
          'source': source,
          'purchases': batch.map((i) => i.toItemJson()).toList(),
        },
        timeout: verifyTimeout,
      );
      final data = _map(ApiClient.unwrap(body));
      // Items are enveloped like a single verify ({success, code, message?,
      // data: {state, ...}}); errors carry only `code` + finish_transaction.
      final results = data.objList('results').map((item) {
        final inner = item['data'] is Map ? item.obj('data') : item;
        final state = inner.str('state').isNotEmpty ? inner.str('state') : item.str('code');
        final outcome = state == BillingCodes.purchasePending
            ? VerifyOutcome.pending
            : state == BillingCodes.storeUnavailable
            ? VerifyOutcome.retry
            : VerifyOutcome.finished;
        return VerifyResult.fromJson(item, outcome: outcome);
      }).toList();
      return SyncResult(
        results: results,
        wallet: data['wallet'] is Map
            ? WalletModel.fromJson(data.obj('wallet'))
            : null,
        subscription: data['subscription'] is Map
            ? SubscriptionStatusModel.fromJson(data.obj('subscription'))
            : null,
      );
    } on ApiException catch (e) {
      if (_isRetryable(e)) {
        return SyncResult(
          results: [for (final _ in batch) const VerifyResult.retry()],
        );
      }
      rethrow;
    }
  }

  @override
  Future<DemoStartResult> startDemo() async => DemoStartResult.fromJson(
    _map(ApiClient.unwrap(await _api.post(ApiEndpoints.demoStart))),
  );

  @override
  Future<DemoSendResult> sendDemoMessage(
    String text, {
    required String idempotencyKey,
  }) async {
    final body = await _api.post(
      ApiEndpoints.demoSend,
      body: {'text': text},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    final data = _map(ApiClient.unwrap(body));
    return DemoSendResult(
      message: MessageModel.fromSent(data.obj('message'), text),
      creditsCharged: data.integer('credits_charged'),
      wallet: data['wallet'] is Map
          ? WalletModel.fromJson(data.obj('wallet'))
          : null,
    );
  }

  // ─── Verify mapping (app plan §10) ───────────────────────────────────────

  /// `ApiClient` hides the 2xx status, so 202 is recognised by its state.
  static VerifyOutcome _successOutcome(Map<String, dynamic> json) {
    final data = json['data'] is Map ? json.obj('data') : json;
    final state = data.str('state').isNotEmpty
        ? data.str('state')
        : json.str('code');
    return state == BillingCodes.purchasePending
        ? VerifyOutcome.pending
        : VerifyOutcome.finished;
  }

  static bool _isRetryable(ApiException e) =>
      e.isNetwork ||
      e.isStoreUnavailable ||
      (e.statusCode ?? 0) >= 500 ||
      e.statusCode == 429;

  /// Maps a non-2xx verify response:
  /// - 503 / 5xx / 429 / timeout / offline → retry (don't finish);
  /// - 401 → rethrow (session expired; the caller parks the purchase);
  /// - 409 / 422 → finished, honouring `finish_transaction` from the body;
  /// - any other 4xx → finished without finishing the store transaction.
  static VerifyResult _fromError(ApiException e) {
    if (_isRetryable(e)) return const VerifyResult.retry();
    if (e.isUnauthorized) throw e;
    final body = e.body is Map
        ? Map<String, dynamic>.from(e.body as Map)
        : <String, dynamic>{};
    final definitive = e.statusCode == 409 || e.statusCode == 422;
    final result = VerifyResult.fromJson({
      ...body,
      'code': e.code ?? body['code'],
      'message': e.message,
    }, outcome: VerifyOutcome.finished);
    if (definitive) return result;
    return VerifyResult(
      outcome: VerifyOutcome.finished,
      code: result.code,
      state: result.state,
      kind: result.kind,
      finishTransaction: false,
      message: result.message,
    );
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}
