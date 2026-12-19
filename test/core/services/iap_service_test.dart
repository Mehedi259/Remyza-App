import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remyza/core/errors/app_exceptions.dart';
import 'package:remyza/core/services/credits_service.dart';
import 'package:remyza/core/services/iap_service.dart';
import 'package:remyza/core/services/session_service.dart';
import 'package:remyza/data/models/billing_models.dart';

import '../../mocks/fake_store_gateway.dart';
import '../../mocks/mock_auth_repository.dart';
import '../../mocks/mock_billing_repository.dart';
import '../../mocks/mock_settings_repository.dart';
import '../../mocks/mock_storage_service.dart';

class _Harness {
  _Harness({String platform = 'apple', bool loggedIn = true}) {
    storage = MockStorageService(loggedIn: loggedIn);
    session = SessionService(storage, MockAuthRepository(storage), MockSettingsRepository());
    session.authState.value = loggedIn;
    gateway = FakeStoreGateway(platform: platform);
    billing = MockBillingRepository();
    credits = CreditsService(billing, session, walletDebounce: Duration.zero);
    iap = IapService(
      gateway,
      billing,
      session,
      credits,
      retryDelays: const [],
      restoreTimeout: Duration.zero,
      listenLifecycle: false,
      notify: (message, {isError = false}) => messages.add(message),
      openUrl: (url) async {
        openedUrls.add(url);
        return true;
      },
    );
  }

  late final MockStorageService storage;
  late final SessionService session;
  late final FakeStoreGateway gateway;
  late final MockBillingRepository billing;
  late final CreditsService credits;
  late final IapService iap;
  final List<String> messages = [];
  final List<Uri> openedUrls = [];

  Future<void> start() async {
    await iap.init();
    await settle();
    billing.verifyCalls.clear();
  }

  Future<void> emit(PurchaseDetails p) async {
    gateway.emit([p]);
    await settle();
  }
}

Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUp(() => Get.testMode = true);

  test('1. iOS purchased → 200 granted: completes once, applies wallet, succeeds', () async {
    final h = _Harness();
    await h.start();
    final wallet = WalletModel.fromJson(const {'balance': 992});
    h.billing.onVerify = (_) => MockBillingRepository.granted(wallet: wallet);

    final p = fakePurchase();
    await h.emit(p);

    expect(h.billing.verifyCalls.single.verificationData, 'tok');
    expect(h.billing.verifyCalls.single.source, 'purchase');
    expect(h.gateway.completed, [p]);
    expect(h.credits.wallet.value?.balance, 992);
    expect(h.iap.state.value, isA<PurchaseSucceeded>());
    expect(h.messages.last, 'Done! 250 credits added.');
  });

  test('2. Android granted with store_finalized → completePurchase NOT called', () async {
    final h = _Harness(platform: 'google');
    await h.start();
    h.billing.onVerify = (_) => MockBillingRepository.granted(storeFinalized: true);

    await h.emit(fakePurchase());

    expect(h.billing.verifyCalls, hasLength(1));
    expect(h.gateway.completed, isEmpty);
    expect(h.iap.state.value, isA<PurchaseSucceeded>());
  });

  test('3. Android subscription with store_finalized false → completes', () async {
    final h = _Harness(platform: 'google');
    await h.start();
    h.billing.onVerify = (_) =>
        MockBillingRepository.granted(kind: 'subscription', credits: 1000);

    await h.emit(fakePurchase(productId: 'chesera_pro_monthly'));

    expect(h.gateway.completed, hasLength(1));
    expect(h.messages.last, 'Welcome to Chesera Pro!');
  });

  test('4. 503/timeout/offline → not completed, queued, retried on resume', () async {
    final h = _Harness();
    await h.start();
    h.billing.onVerify = (_) => const VerifyResult.retry();

    final p = fakePurchase();
    await h.emit(p);

    expect(h.gateway.completed, isEmpty);
    expect(h.iap.retryCount, 1);
    expect(h.iap.state.value, isA<PurchaseVerifyingDelayed>());

    // Network exceptions thrown by the repo are also "retry".
    h.billing.verifyThrows = const ApiException(message: 'offline');
    await h.iap.retryPending();
    expect(h.gateway.completed, isEmpty);
    expect(h.iap.retryCount, 1);

    h.billing.verifyThrows = null;
    h.billing.onVerify = (_) => MockBillingRepository.granted();
    h.iap.onResume();
    await settle();

    expect(h.gateway.completed, [p]);
    expect(h.iap.retryCount, 0);
    expect(h.iap.state.value, isA<PurchaseSucceeded>());
  });

  test('5. 409 purchase_owned_by_other_account → completed, failure shown', () async {
    final h = _Harness();
    await h.start();
    h.billing.onVerify = (_) => const VerifyResult(
      outcome: VerifyOutcome.finished,
      code: BillingCodes.purchaseOwnedByOtherAccount,
      state: BillingCodes.purchaseOwnedByOtherAccount,
      kind: 'subscription',
      finishTransaction: true,
    );

    await h.emit(fakePurchase(productId: 'chesera_pro_monthly'));

    expect(h.gateway.completed, hasLength(1));
    final state = h.iap.state.value;
    expect(state, isA<PurchaseFailed>());
    expect((state as PurchaseFailed).message, contains('belongs to another Chesera account'));
  });

  test('6. 200 granted_to_other_account → completed, info message', () async {
    final h = _Harness();
    await h.start();
    h.billing.onVerify = (_) => const VerifyResult(
      outcome: VerifyOutcome.finished,
      state: BillingCodes.grantedToOtherAccount,
      finishTransaction: true,
    );

    await h.emit(fakePurchase());

    expect(h.gateway.completed, hasLength(1));
    expect(h.iap.state.value, isA<PurchaseNotice>());
    expect(h.messages.last, 'This purchase was added to the Chesera account that made it.');
  });

  test('7. pending → no verify, no complete', () async {
    final h = _Harness();
    await h.start();

    await h.emit(fakePurchase(status: PurchaseStatus.pending, pendingComplete: false));

    expect(h.billing.verifyCalls, isEmpty);
    expect(h.gateway.completed, isEmpty);
    expect(h.iap.state.value, isA<PurchasePending>());
  });

  test('8. purchased while logged out → parked, verified after login', () async {
    final h = _Harness(loggedIn: false);
    await h.start();

    final p = fakePurchase();
    await h.emit(p);
    expect(h.billing.verifyCalls, isEmpty);
    expect(h.iap.parkedCount, 1);

    await h.storage.saveTokens(access: 'a', refresh: 'r');
    h.session.authState.value = true;
    await settle();

    expect(h.billing.verifyCalls, hasLength(1));
    expect(h.gateway.completed, [p]);
    expect(h.iap.parkedCount, 0);
  });

  test('9. canceled with pendingCompletePurchase → completed, idle', () async {
    final h = _Harness();
    await h.start();

    await h.emit(fakePurchase(status: PurchaseStatus.canceled));

    expect(h.gateway.completed, hasLength(1));
    expect(h.billing.verifyCalls, isEmpty);
    expect(h.iap.state.value, isA<PurchaseIdle>());
  });

  test('10. Android itemAlreadyOwned → query past purchases → verify', () async {
    final h = _Harness(platform: 'google');
    await h.start();
    h.billing.onVerify = (_) => MockBillingRepository.granted(storeFinalized: true);
    final owned = fakePurchase(purchaseId: 'GPA.1', token: 'owned-token');
    h.gateway.pastPurchases.add(owned);

    await h.emit(
      fakePurchase(
        status: PurchaseStatus.error,
        purchaseId: null,
        pendingComplete: false,
        error: IAPError(
          source: 'google_play',
          code: 'purchase_error',
          message: 'BillingResponse.itemAlreadyOwned',
        ),
      ),
    );

    expect(h.billing.verifyCalls.single.verificationData, 'owned-token');
    expect(h.billing.verifyCalls.single.source, 'replay');
    expect(h.gateway.completed, isEmpty); // server consumed it
  });

  test('11. buyPack uses autoConsume true on iOS and false on Android', () async {
    for (final platform in ['apple', 'google']) {
      final h = _Harness(platform: platform);
      await h.start();
      for (final pack in h.billing.catalog.creditPacks) {
        h.gateway.addProduct(pack.idFor(platform));
      }
      h.gateway.addProduct('chesera_pro_monthly', price: r'$99.00', rawPrice: 99);
      await h.iap.loadProducts();

      await h.iap.buyPack(h.billing.catalog.creditPacks.first);

      final buy = h.gateway.consumableBuys.single;
      expect(buy.autoConsume, platform == 'apple');
      expect(buy.param.applicationUserName, '3f1c2a8e-7c1d-4b8e-9a51-0c2f5d7e9b10');
    }
  });

  test('12. buySubscription when entitled on the other store → no store call', () async {
    final h = _Harness(platform: 'google'); // wallet fixture: entitled on apple
    await h.start();
    h.gateway.addProduct('chesera_pro_monthly', price: r'$99.00', rawPrice: 99);
    await h.iap.loadProducts();

    await h.iap.buySubscription();

    expect(h.gateway.nonConsumableBuys, isEmpty);
    expect(h.openedUrls, isEmpty);
    final state = h.iap.state.value;
    expect(state, isA<PurchaseManagedElsewhere>());
    expect((state as PurchaseManagedElsewhere).message, contains('App Store'));
  });

  test('13. restore with no events → NothingToRestore after a wallet refresh', () async {
    final h = _Harness();
    h.billing.wallet = WalletModel.fromJson(const {
      'balance': 0,
      'subscription': {'status': 'expired', 'is_entitled': false},
    });
    await h.start();
    final walletCallsBefore = h.billing.walletCalls;

    await h.iap.restore();

    expect(h.gateway.restoreCalls, 1);
    expect(h.billing.walletCalls, greaterThan(walletCallsBefore));
    expect(h.iap.state.value, isA<PurchaseNothingToRestore>());
  });

  test('buySubscription passes the account token and selects the plan', () async {
    final h = _Harness();
    h.billing.wallet = WalletModel.fromJson(const {'balance': 50});
    await h.start();
    h.gateway.addProduct('chesera_pro_monthly', price: r'$99.00', rawPrice: 99);
    await h.iap.loadProducts();

    expect(h.iap.priceFor(h.billing.catalog.plan.product), r'$99.00');
    await h.iap.buySubscription();

    final param = h.gateway.nonConsumableBuys.single;
    expect(param.productDetails.id, 'chesera_pro_monthly');
    expect(param.applicationUserName, '3f1c2a8e-7c1d-4b8e-9a51-0c2f5d7e9b10');
    expect(h.iap.state.value, isA<PurchaseInProgress>());
  });

  test('missing plan product → paywall error state', () async {
    final h = _Harness();
    await h.start();
    await h.iap.loadProducts();
    expect(h.iap.subscriptionDetails.value, isNull);
    expect(h.iap.productsError.value, 'This plan is not available right now.');
  });

  test('store unavailable → friendly error', () async {
    final h = _Harness();
    h.gateway.available = false;
    await h.start();
    await h.iap.loadProducts();
    expect(h.iap.productsError.value, "Purchases aren't available on this device.");
  });

  test('401 during verify parks the purchase', () async {
    final h = _Harness();
    await h.start();
    h.billing.verifyThrows = const ApiException(statusCode: 401, message: 'expired');

    await h.emit(fakePurchase());

    expect(h.iap.parkedCount, 1);
    expect(h.gateway.completed, isEmpty);
  });

  test('restored batch is synced in one call', () async {
    final h = _Harness(platform: 'google');
    await h.start();
    h.gateway.emit([
      fakePurchase(purchaseId: 'a', status: PurchaseStatus.restored),
      fakePurchase(purchaseId: 'b', status: PurchaseStatus.restored),
    ]);
    await settle();

    expect(h.billing.syncCalls.single, hasLength(2));
    expect(h.billing.syncCalls.single.first.source, 'restore');
  });
}
