import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:remyza/core/services/credits_service.dart';
import 'package:remyza/core/services/session_service.dart';
import 'package:remyza/data/models/billing_models.dart';

import '../../helpers/fixtures.dart';
import '../../mocks/mock_auth_repository.dart';
import '../../mocks/mock_billing_repository.dart';
import '../../mocks/mock_settings_repository.dart';
import '../../mocks/mock_storage_service.dart';

void main() {
  setUp(() => Get.testMode = true);

  CreditsService build(MockBillingRepository billing, {Duration debounce = Duration.zero}) {
    final storage = MockStorageService(loggedIn: true);
    final session = SessionService(storage, MockAuthRepository(storage), MockSettingsRepository());
    return CreditsService(billing, session, walletDebounce: debounce);
  }

  test('optimistic before the wallet loads', () {
    final c = build(MockBillingRepository());
    expect(c.canSend, isTrue);
    expect(c.isEmpty, isFalse);
    expect(c.canBuyPacks, isFalse);
  });

  test('subscribed wallet', () async {
    final c = build(MockBillingRepository());
    await c.refreshAll();
    expect(c.canSend, isTrue);
    expect(c.isLow, isFalse);
    expect(c.balance, 742);
    expect(c.isEntitled, isTrue);
    expect(c.canBuyPacks, isTrue);
    expect(c.isTrial, isFalse);
  });

  test('empty trial wallet blocks sending and packs', () async {
    final c = build(
      MockBillingRepository(wallet: WalletModel.fromJson(billingFixtureData('wallet_empty_trial'))),
    );
    await c.refreshAll();
    expect(c.canSend, isFalse);
    expect(c.isEmpty, isTrue);
    expect(c.isLow, isTrue);
    expect(c.blockedReason, BillingCodes.subscriptionRequired);
    expect(c.canBuyPacks, isFalse);
    expect(c.isTrial, isTrue);
    expect(c.pausedFollowups, 3);
  });

  test('packs allowed without a plan when the catalog says so', () async {
    final json = billingFixtureData('catalog')..['topups_require_active_subscription'] = false;
    final c = build(
      MockBillingRepository(
        catalog: BillingCatalog.fromJson(json),
        wallet: WalletModel.fromJson(billingFixtureData('wallet_empty_trial')),
      ),
    );
    await c.refreshAll();
    expect(c.canBuyPacks, isTrue);
  });

  test('wallet refreshes are throttled', () async {
    final billing = MockBillingRepository();
    final c = build(billing, debounce: const Duration(milliseconds: 50));
    await c.refreshWallet();
    await c.refreshWallet();
    await c.refreshWallet();
    expect(billing.walletCalls, 1);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(billing.walletCalls, 2); // one trailing refresh
  });

  test('applyWallet takes the subscription from the wallet', () {
    final c = build(MockBillingRepository());
    c.applyWallet(WalletModel.fromJson(billingFixtureData('wallet')), null);
    expect(c.subscription.value!.platform, 'apple');
    c.clear();
    expect(c.wallet.value, isNull);
  });
}
