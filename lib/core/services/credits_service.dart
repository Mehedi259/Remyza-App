import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../../data/models/billing_models.dart';
import '../interfaces/i_billing_repository.dart';
import 'session_service.dart';

/// Wallet, catalog and subscription state shared by every screen.
/// The server is the source of truth; this only caches what it returned.
class CreditsService extends GetxService {
  CreditsService(
    this._billing,
    this._session, {
    this.walletDebounce = const Duration(seconds: 2),
  });

  final IBillingRepository _billing;
  final SessionService _session;

  /// Minimum gap between two wallet calls; extra calls collapse into one
  /// trailing refresh.
  final Duration walletDebounce;

  final catalog = Rxn<BillingCatalog>();
  final wallet = Rxn<WalletModel>();
  final subscription = Rxn<SubscriptionStatusModel>();

  final catalogLoading = false.obs;
  final catalogError = RxnString();

  // ─── Derived state ───────────────────────────────────────────────────────

  /// Optimistic until the wallet has loaded; the server still enforces.
  bool get canSend => wallet.value?.canSend ?? true;
  bool get isLow => wallet.value?.lowBalance ?? false;
  bool get isEmpty => (wallet.value?.balance ?? 1) == 0;
  int get balance => wallet.value?.balance ?? 0;

  /// `insufficient_credits` | `subscription_required` | `number_not_ready` |
  /// `setup_fee_required` | null
  String? get blockedReason => wallet.value?.sendingBlockedReason;
  bool get isEntitled => subscription.value?.isEntitled ?? false;
  bool get canBuyPacks =>
      isEntitled || !(catalog.value?.topupsRequireActiveSubscription ?? true);

  /// Legacy starter user: not entitled and holding free starter leads.
  bool get isTrial => !isEntitled && (wallet.value?.trial.granted ?? false);

  /// Subscribed and still inside the store's free trial (no phone number
  /// until the first payment goes through).
  bool get inFreeTrial =>
      (subscription.value?.isTrial ?? false) ||
      (isEntitled && (wallet.value?.trial.active ?? false));

  /// When the free trial ends (subscription first, then the wallet).
  DateTime? get freeTrialEndsAt =>
      subscription.value?.trialEndsAt ?? wallet.value?.trial.endsAt;

  int get pausedFollowups => wallet.value?.pausedFollowups ?? 0;
  bool get setupFeeDue =>
      isEntitled &&
      (catalog.value?.plan.setupFeeOn ?? false) &&
      (wallet.value?.setupFee.due ?? false);

  // ─── Refresh ─────────────────────────────────────────────────────────────

  /// Catalog + wallet (the wallet carries the subscription).
  Future<void> refreshAll() async {
    if (!_session.isLoggedIn) return;
    await Future.wait([refreshCatalog(), _loadWallet()]);
  }

  Future<BillingCatalog?> refreshCatalog() async {
    if (!_session.isLoggedIn) return null;
    catalogLoading.value = true;
    try {
      catalog.value = await _billing.getCatalog();
      catalogError.value = null;
    } catch (e) {
      debugPrint('Billing catalog failed: $e');
      catalogError.value =
          "We couldn't load the plan. Check your connection and try again.";
    } finally {
      catalogLoading.value = false;
    }
    return catalog.value;
  }

  /// Returns the cached catalog, loading it once if needed.
  Future<BillingCatalog?> ensureCatalog() async =>
      catalog.value ?? refreshCatalog();

  DateTime? _lastWalletLoad;
  Future<void>? _walletInFlight;
  Timer? _trailing;

  /// Throttled wallet refresh (after sends, purchases, resume, pull-to-refresh).
  Future<void> refreshWallet() {
    if (!_session.isLoggedIn) return Future.value();
    if (_walletInFlight != null) {
      _scheduleTrailing();
      return _walletInFlight!;
    }
    final last = _lastWalletLoad;
    if (last != null && DateTime.now().difference(last) < walletDebounce) {
      _scheduleTrailing();
      return Future.value();
    }
    return _loadWallet();
  }

  void _scheduleTrailing() {
    if (_trailing?.isActive ?? false) return;
    _trailing = Timer(walletDebounce, () => _loadWallet());
  }

  Future<void> _loadWallet() {
    return _walletInFlight ??= () async {
      try {
        applyWallet(await _billing.getWallet(), null);
      } catch (e) {
        debugPrint('Wallet refresh failed: $e');
      } finally {
        _lastWalletLoad = DateTime.now();
        _walletInFlight = null;
      }
    }();
  }

  /// Applies server state returned by verify / demo / wallet calls.
  void applyWallet(WalletModel? w, SubscriptionStatusModel? s) {
    if (w != null) wallet.value = w;
    final sub = s ?? w?.subscription;
    if (sub != null) subscription.value = sub;
  }

  /// Logout: drop everything tied to the previous user.
  void clear() {
    _trailing?.cancel();
    catalog.value = null;
    wallet.value = null;
    subscription.value = null;
    catalogError.value = null;
    _lastWalletLoad = null;
  }

  @override
  void onClose() {
    _trailing?.cancel();
    super.onClose();
  }
}
