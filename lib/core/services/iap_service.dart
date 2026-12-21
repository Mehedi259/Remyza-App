import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/billing_models.dart';
import '../errors/app_exceptions.dart';
import '../interfaces/i_billing_repository.dart';
import '../interfaces/i_store_gateway.dart';
import '../utils/snackbar_helper.dart';
import 'credits_service.dart';
import 'session_service.dart';

// ─── UI state ──────────────────────────────────────────────────────────────

sealed class PurchaseFlowState {
  const PurchaseFlowState();

  /// Blocks double taps (PurchaseProgressOverlay).
  bool get isBusy => false;
}

class PurchaseIdle extends PurchaseFlowState {
  const PurchaseIdle();
}

class PurchaseInProgress extends PurchaseFlowState {
  final String productId;
  const PurchaseInProgress(this.productId);
  @override
  bool get isBusy => true;
}

/// Google "slow card" / Apple Ask-to-Buy.
class PurchasePending extends PurchaseFlowState {
  final String productId;
  const PurchasePending(this.productId);
}

class PurchaseVerifying extends PurchaseFlowState {
  final String productId;
  const PurchaseVerifying(this.productId);
  @override
  bool get isBusy => true;
}

/// The backend couldn't answer yet; the purchase is kept and retried.
class PurchaseVerifyingDelayed extends PurchaseFlowState {
  const PurchaseVerifyingDelayed();
}

class PurchaseSucceeded extends PurchaseFlowState {
  final VerifyResult result;
  final String message;
  const PurchaseSucceeded(this.result, this.message);
}

/// Not an error, not credited to this account (e.g. granted to the buyer's
/// other Chesera account).
class PurchaseNotice extends PurchaseFlowState {
  final String message;
  const PurchaseNotice(this.message);
}

class PurchaseFailed extends PurchaseFlowState {
  final String message;
  final bool canRetry;
  const PurchaseFailed(this.message, {this.canRetry = false});
}

class PurchaseRestoring extends PurchaseFlowState {
  const PurchaseRestoring();
  @override
  bool get isBusy => true;
}

class PurchaseRestored extends PurchaseFlowState {
  const PurchaseRestored();
}

class PurchaseNothingToRestore extends PurchaseFlowState {
  const PurchaseNothingToRestore();
}

/// The plan is billed by the other store (cross-store guard).
class PurchaseManagedElsewhere extends PurchaseFlowState {
  final String storeName;
  const PurchaseManagedElsewhere(this.storeName);

  String get message =>
      'Your Chesera Pro plan is billed through $storeName. '
      'Manage or cancel it on that device or account.';
}

typedef BillingNotifier = void Function(String message, {bool isError});

/// One Google Play subscription entry: its base plan and offer (null offer =
/// the plain base plan).
typedef SubscriptionOfferRef = ({String basePlanId, String? offerId});

/// Index of the Google Play entry to buy, or null when none fits:
/// 1. the free-trial offer [trialOfferId] on [basePlanId] (when non-empty and
///    returned — Play only returns offers the user is still eligible for);
/// 2. otherwise the base plan [basePlanId] without an offer.
/// A null [basePlanId] matches any base plan.
int? pickSubscriptionOffer(
  List<SubscriptionOfferRef> entries, {
  String? basePlanId,
  String? trialOfferId,
}) {
  bool onPlan(SubscriptionOfferRef e) =>
      basePlanId == null || e.basePlanId == basePlanId;
  if (trialOfferId != null && trialOfferId.isNotEmpty) {
    for (var i = 0; i < entries.length; i++) {
      if (onPlan(entries[i]) && entries[i].offerId == trialOfferId) return i;
    }
  }
  for (var i = 0; i < entries.length; i++) {
    if (onPlan(entries[i]) && entries[i].offerId == null) return i;
  }
  return null;
}

class _Pending {
  final PurchaseDetails purchase;
  final String source;
  const _Pending(this.purchase, this.source);
}

/// Purchase engine (app plan §5). Rules:
/// - verify with the backend first, `completePurchase` second, and only when
///   the backend says `finish_transaction`;
/// - never complete on 503 / timeout / offline: retry with backoff, then on
///   resume and login;
/// - Android consumables use `autoConsume: false` (the server consumes);
/// - purchases seen while logged out are parked until login.
class IapService extends GetxService {
  IapService(
    this._gateway,
    this._billing,
    this._session,
    this._credits, {
    List<Duration>? retryDelays,
    this.restoreTimeout = const Duration(seconds: 12),
    this.listenLifecycle = true,
    BillingNotifier? notify,
    Future<bool> Function(Uri url)? openUrl,
  }) : _retryDelays = retryDelays ?? _defaultRetryDelays,
       _notify = notify ?? _snackbar,
       _openUrl = openUrl ?? _launchExternal;

  static const _defaultRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
    Duration(seconds: 32),
  ];

  final IStoreGateway _gateway;
  final IBillingRepository _billing;
  final SessionService _session;
  final CreditsService _credits;
  final List<Duration> _retryDelays;
  final Duration restoreTimeout;
  final bool listenLifecycle;
  final BillingNotifier _notify;
  final Future<bool> Function(Uri url) _openUrl;

  final state = Rx<PurchaseFlowState>(const PurchaseIdle());
  final storeAvailable = true.obs;

  /// Store products by store id; the plan id maps to [subscriptionDetails].
  final products = <String, ProductDetails>{}.obs;
  final subscriptionDetails = Rxn<ProductDetails>();
  final productsLoading = false.obs;
  final productsError = RxnString();

  final Map<String, _Pending> _parked = {};
  final Map<String, _Pending> _retry = {};
  final Set<String> _inFlight = {};
  int _retryRound = 0;
  Timer? _retryTimer;
  bool _restoring = false;
  bool _wasLoggedIn = false;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  AppLifecycleListener? _lifecycle;

  String get platform => _gateway.platform;
  bool get isIOS => _gateway.isIOS;
  String get storeName => isIOS ? 'App Store' : 'Google Play';

  @visibleForTesting
  int get parkedCount => _parked.length;
  @visibleForTesting
  int get retryCount => _retry.length;

  // ─── Startup ─────────────────────────────────────────────────────────────

  /// Must run before `runApp` so purchases finished while the app was closed
  /// (re-delivered on launch) are never missed.
  Future<void> init() async {
    _purchaseSub = _gateway.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('Purchase stream error: $e'),
    );
    _wasLoggedIn = _session.isLoggedIn;
    _session.authState.addListener(_onAuthChanged);
    if (listenLifecycle) {
      _lifecycle = AppLifecycleListener(onResume: onResume);
    }
    try {
      // Don't hold app start on a slow billing connection; loadProducts()
      // checks again before showing products.
      storeAvailable.value = await _gateway.isAvailable().timeout(
        const Duration(seconds: 3),
        onTimeout: () => false,
      );
    } catch (e) {
      debugPrint('Store availability check failed: $e');
      storeAvailable.value = false;
    }
    if (_session.isLoggedIn) unawaited(_afterLogin());
  }

  void _onAuthChanged() {
    final loggedIn = _session.authState.value && _session.isLoggedIn;
    if (loggedIn && !_wasLoggedIn) {
      _wasLoggedIn = true;
      unawaited(_afterLogin());
    } else if (!loggedIn && _wasLoggedIn) {
      _wasLoggedIn = false;
      _afterLogout();
    }
  }

  Future<void> _afterLogin() async {
    final parked = _parked.values.toList();
    _parked.clear();
    for (final p in parked) {
      await _verifyAndFinish(p.purchase, source: p.source);
    }
    if (!isIOS) await reconcileOwnedPurchases(announce: false);
    await _credits.refreshAll();
  }

  void _afterLogout() {
    state.value = const PurchaseIdle();
    _retryTimer?.cancel();
    // Keep unverified purchases (memory only) and verify them after the next
    // login; the backend's ownership rules decide who gets them.
    _parked.addAll(_retry);
    _retry.clear();
    _retryRound = 0;
    products.clear();
    subscriptionDetails.value = null;
    _credits.clear();
  }

  /// App resumed: retry delayed verifications and refresh the wallet.
  void onResume() {
    if (!_session.isLoggedIn) return;
    if (_retry.isNotEmpty) unawaited(retryPending());
    unawaited(_credits.refreshWallet());
  }

  // ─── Products ────────────────────────────────────────────────────────────

  /// Queries the plan, the packs and (when ON) the setup fee. Ids the store
  /// doesn't know are simply hidden.
  Future<void> loadProducts({bool force = false}) async {
    if (productsLoading.value) return;
    if (!force && subscriptionDetails.value != null) return;
    productsLoading.value = true;
    productsError.value = null;
    try {
      if (!storeAvailable.value) {
        storeAvailable.value = await _gateway.isAvailable();
      }
      if (!storeAvailable.value) {
        productsError.value = "Purchases aren't available on this device.";
        return;
      }
      final catalog = await _credits.ensureCatalog();
      if (catalog == null) {
        productsError.value =
            _credits.catalogError.value ??
            "We couldn't load the plan. Please try again.";
        return;
      }
      final plan = catalog.plan;
      final planId = plan.product.idFor(platform);
      final ids = <String>{
        planId,
        for (final pack in catalog.creditPacks) pack.idFor(platform),
        if (plan.setupFeeOn) plan.setupFee.product!.idFor(platform),
      };
      ids.removeWhere((id) => id.isEmpty); // plan/product may be null
      if (ids.isEmpty) {
        productsError.value = 'This plan is not available right now.';
        return;
      }
      final response = await _gateway.queryProductDetails(ids);
      final subs = <ProductDetails>[];
      final found = <String, ProductDetails>{};
      for (final pd in response.productDetails) {
        if (pd.id == planId) {
          subs.add(pd);
        } else {
          found[pd.id] = pd;
        }
      }
      final sub = selectSubscriptionDetails(
        subs,
        plan.product.googleBasePlanId,
        trialOfferId: plan.product.googleTrialOfferId,
      );
      if (sub != null) found[planId] = sub;
      products.assignAll(found);
      subscriptionDetails.value = sub;
      if (sub == null) {
        productsError.value = 'This plan is not available right now.';
      }
    } catch (e) {
      debugPrint('Loading store products failed: $e');
      productsError.value =
          "We couldn't reach the $storeName. Please try again.";
    } finally {
      productsLoading.value = false;
    }
  }

  /// Android returns one entry per base plan / offer. Prefer the free-trial
  /// offer [trialOfferId] on [basePlanId] (Play only returns offers the user
  /// is eligible for), else the base plan without an offer. Other platforms:
  /// the first entry (Apple applies the introductory offer itself).
  @visibleForTesting
  static ProductDetails? selectSubscriptionDetails(
    List<ProductDetails> candidates,
    String? basePlanId, {
    String? trialOfferId,
  }) {
    if (candidates.isEmpty) return null;
    final google = <GooglePlayProductDetails>[];
    final offers = <SubscriptionOfferRef>[];
    for (final pd in candidates) {
      if (pd is GooglePlayProductDetails) {
        final index = pd.subscriptionIndex;
        final details = pd.productDetails.subscriptionOfferDetails;
        if (index == null || details == null || index >= details.length) {
          continue;
        }
        final offer = details[index];
        google.add(pd);
        offers.add((basePlanId: offer.basePlanId, offerId: offer.offerId));
      }
    }
    final picked = pickSubscriptionOffer(
      offers,
      basePlanId: basePlanId,
      trialOfferId: trialOfferId,
    );
    if (picked != null) return google[picked];
    final nonGoogle = candidates.where((pd) => pd is! GooglePlayProductDetails);
    return nonGoogle.isNotEmpty ? nonGoogle.first : null;
  }

  ProductDetails? productFor(StoreProductRef ref) =>
      products[ref.idFor(platform)];

  /// Store-localized price string, or null when the product isn't loaded.
  String? priceFor(StoreProductRef ref) => productFor(ref)?.price;

  // ─── Buying ──────────────────────────────────────────────────────────────

  String? get _accountToken {
    final token = _credits.catalog.value?.billingAccountToken;
    return (token == null || token.isEmpty) ? null : token;
  }

  Future<void> buySubscription() async {
    if (state.value.isBusy) return;
    final sub = _credits.subscription.value;
    if (sub != null && sub.isEntitled) {
      if (sub.platform != null && sub.platform != platform) {
        state.value = PurchaseManagedElsewhere(sub.storeName);
        return;
      }
      await openManageSubscription();
      return;
    }
    final pd = subscriptionDetails.value;
    if (pd == null) {
      _fail('This plan is not available right now.');
      return;
    }
    await _startBuy(
      pd,
      () => _gateway.buyNonConsumable(
        PurchaseParam(productDetails: pd, applicationUserName: _accountToken),
      ),
    );
  }

  /// Packs are offered only to subscribers (D2); a paid pack is always
  /// credited by the backend.
  Future<void> buyPack(StoreProductRef pack) async {
    if (state.value.isBusy) return;
    final pd = productFor(pack);
    if (pd == null) {
      _fail("This item isn't available right now.");
      return;
    }
    await _startBuy(
      pd,
      () => _gateway.buyConsumable(
        PurchaseParam(productDetails: pd, applicationUserName: _accountToken),
        // iOS asserts true; Android false → the SERVER consumes after verifying.
        autoConsume: isIOS,
      ),
    );
  }

  Future<void> buySetupFee() async {
    final product = _credits.catalog.value?.plan.setupFee.product;
    if (product == null) return;
    await buyPack(product);
  }

  Future<void> _startBuy(ProductDetails pd, Future<bool> Function() buy) async {
    state.value = PurchaseInProgress(pd.id);
    try {
      final started = await buy();
      if (!started) {
        // Android returns false for ITEM_ALREADY_OWNED (an unconsumed pack).
        if (!isIOS) await reconcileOwnedPurchases(announce: true);
        if (state.value is PurchaseInProgress) {
          _fail(
            "The purchase couldn't be started. Please try again.",
            canRetry: true,
          );
        }
      }
    } on PlatformException catch (e) {
      debugPrint('Purchase failed to start: ${e.code} ${e.message}');
      _fail(
        "The purchase couldn't be started. Please try again.",
        canRetry: true,
      );
    }
  }

  // ─── Purchase updates (state machine) ────────────────────────────────────

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    final restored = <PurchaseDetails>[];
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          state.value = PurchasePending(p.productID);
        case PurchaseStatus.canceled:
          state.value = const PurchaseIdle();
          await _complete(p);
        case PurchaseStatus.error:
          if (_isItemAlreadyOwned(p.error)) {
            await reconcileOwnedPurchases(announce: true);
            break;
          }
          await _complete(p);
          _fail(_friendlyStoreError(p.error), canRetry: true);
        case PurchaseStatus.purchased:
          if (!_session.isLoggedIn) {
            _parked[_key(p)] = _Pending(p, 'purchase');
            break;
          }
          await _verifyAndFinish(p, source: 'purchase');
        case PurchaseStatus.restored:
          if (!_session.isLoggedIn) {
            _parked[_key(p)] = _Pending(p, 'restore');
            break;
          }
          restored.add(p);
      }
    }
    if (restored.length == 1) {
      await _verifyAndFinish(restored.single, source: 'restore');
    } else if (restored.length > 1) {
      await _syncBatch([
        for (final p in restored) _Pending(p, 'restore'),
      ], source: 'restore');
    }
  }

  Future<void> _verifyAndFinish(
    PurchaseDetails p, {
    required String source,
    bool announce = true,
  }) async {
    final key = _key(p);
    if (!_inFlight.add(key)) return;
    if (announce && !_restoring) state.value = PurchaseVerifying(p.productID);
    VerifyResult res;
    try {
      res = await _billing.verifyPurchase(_requestFor(p, source));
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        _parked[key] = _Pending(p, source);
        _inFlight.remove(key);
        if (state.value is PurchaseVerifying) {
          state.value = const PurchaseIdle();
        }
        return;
      }
      res = const VerifyResult.retry();
    } catch (e) {
      debugPrint('Verify failed: $e');
      res = const VerifyResult.retry();
    }
    _inFlight.remove(key);
    await _apply(_Pending(p, source), res, announce: announce);
  }

  Future<void> _syncBatch(
    List<_Pending> items, {
    required String source,
  }) async {
    final fresh = items.where((i) => _inFlight.add(_key(i.purchase))).toList();
    if (fresh.isEmpty) return;
    SyncResult sync;
    try {
      sync = await _billing.syncPurchases(platform, [
        for (final i in fresh) _requestFor(i.purchase, source),
      ], source: source);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        for (final i in fresh) {
          _inFlight.remove(_key(i.purchase));
          _parked[_key(i.purchase)] = i;
        }
        return;
      }
      sync = SyncResult(
        results: [for (final _ in fresh) const VerifyResult.retry()],
      );
    } catch (e) {
      debugPrint('Sync failed: $e');
      sync = SyncResult(
        results: [for (final _ in fresh) const VerifyResult.retry()],
      );
    } finally {
      for (final i in fresh) {
        _inFlight.remove(_key(i.purchase));
      }
    }
    for (var n = 0; n < fresh.length; n++) {
      final res = n < sync.results.length
          ? sync.results[n]
          : const VerifyResult.retry();
      await _apply(fresh[n], res, announce: !_restoring, applyWallet: false);
    }
    _credits.applyWallet(sync.wallet, sync.subscription);
    if (sync.wallet == null) unawaited(_credits.refreshWallet());
  }

  Future<void> _apply(
    _Pending item,
    VerifyResult res, {
    required bool announce,
    bool applyWallet = true,
  }) async {
    final p = item.purchase;
    final key = _key(p);
    switch (res.outcome) {
      case VerifyOutcome.finished:
        if (_shouldComplete(p, res)) await _complete(p);
        _retry.remove(key);
        if (_retry.isEmpty) _retryRound = 0;
        if (applyWallet) {
          _credits.applyWallet(res.wallet, res.subscription);
          if (res.wallet == null) unawaited(_credits.refreshWallet());
        }
        // Background replays stay quiet unless something was newly added.
        final quiet = !announce && res.state != BillingCodes.granted;
        if (quiet || _restoring) return;
        final message = messageFor(res);
        if (res.isSuccess) {
          state.value = PurchaseSucceeded(res, message);
          _notify(message, isError: false);
        } else if (res.state == BillingCodes.grantedToOtherAccount) {
          state.value = PurchaseNotice(message);
          _notify(message, isError: false);
        } else {
          state.value = PurchaseFailed(message);
          _notify(message, isError: true);
        }
      case VerifyOutcome.pending:
        if (announce && !_restoring) state.value = PurchasePending(p.productID);
      case VerifyOutcome.retry:
        _retry[key] = item;
        _scheduleRetry();
        if (announce && !_restoring) {
          state.value = const PurchaseVerifyingDelayed();
        }
    }
  }

  /// Google + `store_finalized` → the server already acknowledged/consumed.
  bool _shouldComplete(PurchaseDetails p, VerifyResult r) =>
      p.pendingCompletePurchase &&
      r.finishTransaction &&
      !(platform == BillingCodes.google && r.storeFinalized);

  Future<void> _complete(PurchaseDetails p) async {
    if (!p.pendingCompletePurchase) return;
    try {
      await _gateway.completePurchase(p);
    } catch (e) {
      debugPrint('completePurchase failed: $e');
    }
  }

  VerifyPurchaseRequest _requestFor(PurchaseDetails p, String source) =>
      VerifyPurchaseRequest(
        platform: platform,
        productId: p.productID,
        // Android: purchaseToken · iOS StoreKit 2: signed transaction JWS.
        verificationData: p.verificationData.serverVerificationData,
        transactionId: p.purchaseID,
        source: source,
      );

  static String _key(PurchaseDetails p) {
    final id = p.purchaseID;
    return (id != null && id.isNotEmpty)
        ? '${p.productID}:$id'
        : '${p.productID}:${p.verificationData.serverVerificationData}';
  }

  // ─── Retry ───────────────────────────────────────────────────────────────

  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (_retryRound >= _retryDelays.length) return; // resume / login take over
    final delay = _retryDelays[_retryRound];
    _retryRound++;
    _retryTimer = Timer(delay, () => unawaited(retryPending()));
  }

  /// Re-verifies purchases whose verification couldn't reach the backend
  /// ("Check again", resume, login).
  Future<void> retryPending() async {
    if (_retry.isEmpty || !_session.isLoggedIn) return;
    final items = _retry.values.toList();
    if (items.length == 1) {
      final item = items.single;
      await _verifyAndFinish(item.purchase, source: item.source);
    } else {
      await _syncBatch(items, source: 'replay');
    }
  }

  // ─── Android owned-item reconcile ────────────────────────────────────────

  /// Unconsumed packs (e.g. the app died before verifying) block buying the
  /// same pack again. Verify each; the server consumes it.
  Future<void> reconcileOwnedPurchases({bool announce = false}) async {
    if (isIOS) return;
    List<PurchaseDetails> past;
    try {
      past = await _gateway.queryPastPurchasesAndroid();
    } catch (e) {
      debugPrint('queryPastPurchases failed: $e');
      return;
    }
    for (final p in past) {
      if (p.status != PurchaseStatus.purchased &&
          p.status != PurchaseStatus.restored) {
        continue;
      }
      if (!_session.isLoggedIn) {
        _parked[_key(p)] = _Pending(p, 'replay');
        continue;
      }
      await _verifyAndFinish(p, source: 'replay', announce: announce);
    }
    if (state.value is PurchaseInProgress) state.value = const PurchaseIdle();
  }

  static bool _isItemAlreadyOwned(IAPError? error) {
    if (error == null) return false;
    final text = '${error.code} ${error.message} ${error.details ?? ''}'
        .toLowerCase();
    return text.contains('itemalreadyowned') ||
        text.contains('item_already_owned');
  }

  // ─── Restore ─────────────────────────────────────────────────────────────

  /// Restored items arrive on the stream as [PurchaseStatus.restored] and are
  /// verified with `source: restore`. Consumed packs are never returned by
  /// either store; the backend ledger keeps them.
  Future<void> restore() async {
    if (state.value.isBusy) return;
    _restoring = true;
    state.value = const PurchaseRestoring();
    try {
      await _gateway.restorePurchases(applicationUserName: _accountToken);
      if (!isIOS) await reconcileOwnedPurchases(announce: false);
      await Future<void>.delayed(restoreTimeout);
    } catch (e) {
      debugPrint('Restore failed: $e');
    }
    _restoring = false;
    await _credits.refreshAll();
    if (_credits.isEntitled) {
      state.value = const PurchaseRestored();
      _notify(
        'Your Chesera Pro plan is active on this account.',
        isError: false,
      );
    } else {
      state.value = const PurchaseNothingToRestore();
      _notify('No active subscription was found to restore.', isError: false);
    }
  }

  // ─── Manage subscription ─────────────────────────────────────────────────

  Uri get manageSubscriptionUri {
    final url = _credits.subscription.value?.manageUrl;
    if (url != null && url.isNotEmpty) return Uri.parse(url);
    if (isIOS) return Uri.parse('https://apps.apple.com/account/subscriptions');
    final productId =
        _credits.catalog.value?.plan.product.googleProductId ??
        'chesera_pro_monthly';
    return Uri.parse(
      'https://play.google.com/store/account/subscriptions'
      '?sku=$productId&package=com.chesera.app',
    );
  }

  Future<void> openManageSubscription() async {
    final sub = _credits.subscription.value;
    if (sub != null &&
        sub.isEntitled &&
        sub.platform != null &&
        sub.platform != platform) {
      state.value = PurchaseManagedElsewhere(sub.storeName);
      _notify(PurchaseManagedElsewhere(sub.storeName).message, isError: false);
      return;
    }
    final ok = await _openUrl(manageSubscriptionUri);
    if (!ok) {
      _notify("Couldn't open your subscription settings.", isError: true);
    }
  }

  /// Clears a terminal state once the UI has shown it.
  void resetState() {
    if (!state.value.isBusy) state.value = const PurchaseIdle();
  }

  // ─── Messages ────────────────────────────────────────────────────────────

  void _fail(String message, {bool canRetry = false}) {
    state.value = PurchaseFailed(message, canRetry: canRetry);
    _notify(message, isError: true);
  }

  String _friendlyStoreError(IAPError? error) =>
      "The purchase couldn't be completed. You haven't been charged — please try again.";

  /// User-facing message for a verify result (app plan §10).
  String messageFor(VerifyResult r) {
    switch (r.state) {
      case BillingCodes.granted:
        if (r.isSubscription) return 'Welcome to Chesera Pro!';
        if (r.kind == 'setup_fee') {
          return "Setup complete. We're activating your number.";
        }
        return r.creditsGranted == 1
            ? 'Done! 1 lead added.'
            : 'Done! ${r.creditsGranted} leads added.';
      case BillingCodes.alreadyGranted:
        return 'This purchase is already on your account.';
      case BillingCodes.grantedToOtherAccount:
        return 'This purchase was added to the Chesera account that made it.';
      case BillingCodes.purchaseOwnedByOtherAccount:
        return 'This $storeName subscription belongs to another Chesera account. '
            'Sign in with that account, or manage the subscription in your store settings.';
      case BillingCodes.invalidPurchase:
        return "We couldn't verify this purchase. If you were charged, contact support — you'll be refunded.";
      case BillingCodes.testPurchaseNotEntitled:
        return "Test purchases aren't enabled for this account.";
      case BillingCodes.purchasePending:
        return "Waiting for payment approval. We'll add it automatically.";
      default:
        return r.message ??
            "We couldn't confirm this purchase. Please try again.";
    }
  }

  static void _snackbar(String message, {bool isError = false}) {
    if (isError) {
      SnackbarHelper.showError(message);
    } else {
      SnackbarHelper.showSuccess(message);
    }
  }

  static Future<bool> _launchExternal(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('launchUrl failed: $e');
      return false;
    }
  }

  @override
  void onClose() {
    _purchaseSub?.cancel();
    _retryTimer?.cancel();
    _lifecycle?.dispose();
    _session.authState.removeListener(_onAuthChanged);
    super.onClose();
  }
}
