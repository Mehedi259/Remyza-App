import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/core/services/iap_service.dart';

void main() {
  const base = (basePlanId: 'monthly', offerId: null);
  const trial = (basePlanId: 'monthly', offerId: 'free-trial-7d');
  const promo = (basePlanId: 'monthly', offerId: 'promo');
  const yearly = (basePlanId: 'yearly', offerId: null);

  test('prefers the free-trial offer when Play returns it', () {
    expect(
      pickSubscriptionOffer(
        [base, promo, trial],
        basePlanId: 'monthly',
        trialOfferId: 'free-trial-7d',
      ),
      2,
    );
  });

  test('falls back to the base plan when the user is not eligible', () {
    // Play omits offers the user can't use.
    expect(
      pickSubscriptionOffer(
        [promo, base],
        basePlanId: 'monthly',
        trialOfferId: 'free-trial-7d',
      ),
      1,
    );
  });

  test('no / empty trial offer id → base plan without an offer', () {
    expect(pickSubscriptionOffer([trial, base], basePlanId: 'monthly'), 1);
    expect(
      pickSubscriptionOffer([trial, base], basePlanId: 'monthly', trialOfferId: ''),
      1,
    );
  });

  test('the offer must be on the requested base plan', () {
    const yearlyTrial = (basePlanId: 'yearly', offerId: 'free-trial-7d');
    expect(
      pickSubscriptionOffer(
        [yearlyTrial, yearly, base],
        basePlanId: 'monthly',
        trialOfferId: 'free-trial-7d',
      ),
      2,
    );
  });

  test('null base plan matches any; nothing fits → null', () {
    expect(pickSubscriptionOffer([yearly], trialOfferId: 'free-trial-7d'), 0);
    expect(pickSubscriptionOffer([promo], basePlanId: 'monthly'), isNull);
    expect(pickSubscriptionOffer(const [], basePlanId: 'monthly'), isNull);
  });
}
