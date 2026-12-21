import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/data/models/billing_models.dart';
import 'package:remyza/data/models/paginated.dart';

import '../../helpers/fixtures.dart';

void main() {
  test('catalog parses plan, packs, costs and legal links', () {
    final c = BillingCatalog.fromJson(billingFixtureData('catalog'));
    expect(c.billingAccountToken, '3f1c2a8e-7c1d-4b8e-9a51-0c2f5d7e9b10');
    expect(c.plan.name, 'Chesera Pro');
    expect(c.plan.monthlyCredits, 500);
    expect(c.plan.product.idFor('google'), 'chesera_pro_monthly');
    expect(c.plan.product.googleBasePlanId, 'monthly');
    expect(c.plan.setupFeeOn, isFalse);
    expect(c.plan.marketingBadge.visible, isTrue);
    expect(c.creditPacks.map((p) => p.code), ['leads_100', 'leads_500', 'leads_1000']);
    expect(c.creditPacks.map((p) => p.credits), [100, 500, 1000]);
    expect(c.creditPacks[1].badge, 'Popular');
    expect(c.creditPacks[0].badge, isNull);
    expect(c.creditCosts.mmsOutbound, 0);
    expect(c.rollover.enabled, isFalse);
    expect(c.trial.credits, 50);
    expect(c.topupsRequireActiveSubscription, isTrue);
    expect(c.legal.privacyUrl, 'https://trychesera.com/legal/privacy');
  });

  test('catalog parses the leads fields', () {
    final c = BillingCatalog.fromJson(billingFixtureData('catalog'));
    expect(c.unit, 'lead');
    expect(c.leadDefinition, startsWith('A lead is one person who messages you.'));
    expect(c.trial.enabled, isTrue);
    expect(c.trial.days, 7);
    expect(c.trial.includesNumber, isFalse);
    expect(c.plan.product.googleTrialOfferId, 'free-trial-7d');
    // Empty string → no offer.
    expect(c.creditPacks.first.googleTrialOfferId, isNull);
  });

  test('catalog without the new keys still parses', () {
    final json = billingFixtureData('catalog')
      ..remove('unit')
      ..remove('lead_definition')
      ..['trial'] = {'enabled': true, 'credits': 50};
    ((json['plan'] as Map)['product'] as Map).remove('google_trial_offer_id');
    final c = BillingCatalog.fromJson(json);
    expect(c.unit, 'lead');
    expect(c.leadDefinition, isEmpty);
    expect(c.trial.days, 0);
    expect(c.trial.includesNumber, isFalse);
    expect(c.plan.product.googleTrialOfferId, isNull);
    final empty = BillingCatalog.fromJson(const {});
    expect(empty.trial.enabled, isFalse);
    expect(empty.creditPacks, isEmpty);
  });

  test('free-trial wallet parses trial, counted leads and subscription', () {
    final w = WalletModel.fromJson(billingFixtureData('wallet_free_trial'));
    expect(w.balance, 38);
    expect(w.leadsCountedThisPeriod, 12);
    expect(w.trial.active, isTrue);
    expect(w.trial.endsAt!.toUtc(), DateTime.utc(2026, 12, 28, 10));
    expect(w.subscription!.isTrial, isTrue);
    expect(w.subscription!.trialEndsAt!.toUtc(), DateTime.utc(2026, 12, 28, 10));
    expect(w.subscription!.isEntitled, isTrue);
  });

  test('wallet and subscription without the new keys', () {
    final w = WalletModel.fromJson(billingFixtureData('wallet'));
    expect(w.leadsCountedThisPeriod, isNull);
    expect(w.trial.active, isFalse);
    expect(w.trial.endsAt, isNull);
    expect(w.subscription!.isTrial, isFalse);
    expect(w.subscription!.trialEndsAt, isNull);
  });

  test('setup fee ON parses its product', () {
    final json = billingFixtureData('catalog');
    (json['plan'] as Map)['setup_fee'] = {
      'enabled': true,
      'product': {'code': 'pro_setup_fee', 'apple_product_id': 'pro_setup_fee', 'google_product_id': 'pro_setup_fee'},
    };
    final c = BillingCatalog.fromJson(json);
    expect(c.plan.setupFeeOn, isTrue);
    expect(c.plan.setupFee.product!.idFor('apple'), 'pro_setup_fee');
  });

  test('wallet parses breakdown, expiry and subscription', () {
    final w = WalletModel.fromJson(billingFixtureData('wallet'));
    expect(w.balance, 742);
    expect(w.breakdown.rollover, 92);
    expect(w.nextExpiry!.credits, 92);
    expect(w.nextExpiry!.expiresAt!.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(w.canSend, isTrue);
    expect(w.sendingBlockedReason, isNull);
    expect(w.subscription!.isEntitled, isTrue);
    expect(w.subscription!.storeName, 'App Store');
  });

  test('empty trial wallet', () {
    final w = WalletModel.fromJson(billingFixtureData('wallet_empty_trial'));
    expect(w.canSend, isFalse);
    expect(w.sendingBlockedReason, BillingCodes.subscriptionRequired);
    expect(w.nextExpiry, isNull);
    expect(w.pausedFollowups, 3);
    expect(w.trial.demoAvailable, isTrue);
    expect(w.subscription!.platform, isNull);
  });

  test('transactions page and categories', () {
    final page = Paginated.fromJson(billingFixture('transactions'), CreditTransactionModel.fromJson);
    expect(page.count, 57);
    expect(page.hasMore, isTrue);
    expect(page.results.map((t) => t.category), ['usage', 'purchases', 'expired']);
    expect(page.results.first.amount, -2);
    expect(page.results[1].isCredit, isTrue);
  });

  test('usage summary', () {
    final u = UsageSummaryModel.fromJson(billingFixtureData('usage'));
    expect(u.totals.creditsUsed, 258);
    expect(u.byType, hasLength(3));
    expect(u.byType.first.label, 'SMS sent');
  });

  test('subscription status helpers', () {
    final s = SubscriptionStatusModel.fromJson(billingFixtureData('subscription'));
    expect(s.isCanceling, isFalse);
    expect(s.hasPaymentProblem, isFalse);
    final grace = SubscriptionStatusModel.fromJson(const {'status': 'grace_period', 'is_entitled': true});
    expect(grace.hasPaymentProblem, isTrue);
    final canceling = SubscriptionStatusModel.fromJson(const {'status': 'active', 'is_entitled': true, 'will_renew': false});
    expect(canceling.isCanceling, isTrue);
  });

  test('demo start', () {
    final d = DemoStartResult.fromJson(billingFixtureData('demo_start'));
    expect(d.sent, isTrue);
    expect(d.demoLeadId, '812');
    expect(d.wallet!.balance, 49);
  });
}
