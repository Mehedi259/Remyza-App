import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/data/models/billing_models.dart';
import 'package:remyza/modules/billing/widgets/billing_copy.dart';

import '../../../helpers/fixtures.dart';

BillingCatalog _catalog({Map<String, dynamic>? trial}) {
  final json = billingFixtureData('catalog');
  if (trial != null) json['trial'] = trial;
  return BillingCatalog.fromJson(json);
}

void main() {
  test('plan features come from the catalog numbers', () {
    expect(BillingCopy.planFeatures(_catalog().plan), [
      '500 leads every month',
      '1 phone number',
      'All features',
    ]);
  });

  test('trial button and line', () {
    final c = _catalog();
    expect(BillingCopy.hasTrial(c), isTrue);
    expect(BillingCopy.subscribeLabel(c, r'$99.00'), 'Start 7-day free trial');
    expect(
      BillingCopy.trialLine(c),
      '7 days free with 50 leads. Your phone number is set up after your first payment.',
    );
  });

  test('no trial → subscribe with price', () {
    final c = _catalog(trial: {'enabled': false, 'credits': 0});
    expect(BillingCopy.hasTrial(c), isFalse);
    expect(BillingCopy.subscribeLabel(c, r'$99.00'), r'Subscribe for $99.00/month');
  });

  test('reset and extra-leads lines', () {
    final c = _catalog();
    expect(BillingCopy.resetLine(c), 'Your 500 monthly leads reset every month.');
    expect(
      BillingCopy.extraLeadsLine(500),
      'Extra leads never expire and are used after your monthly 500.',
    );
  });

  test('iOS disclosure mentions the free trial, then the auto-renew price', () {
    final text = BillingCopy.disclosure(catalog: _catalog(), price: r'$99.00', isIOS: true);
    expect(text, startsWith('New subscribers get a 7-day free trial that includes 50 leads'));
    expect(text, contains(r'After the trial, Chesera Pro is $99.00 per month'));
    expect(text, contains('500 leads every month and 1 phone number'));
    expect(text, contains('charged to your Apple Account when the trial ends'));
    expect(text, contains('renews automatically every month'));
    expect(text, contains('at least 24 hours before the end of the current period'));
    expect(text, contains('Your 500 monthly leads reset every month.'));
    expect(text, isNot(contains('credit')));
    expect(text, isNot(contains('roll over')));
    expect(
      text.indexOf('free trial'),
      lessThan(text.indexOf('renews automatically')),
    );
  });

  test('Google disclosure mentions the trial and Google Play billing', () {
    final text = BillingCopy.disclosure(catalog: _catalog(), price: r'$99.00', isIOS: false);
    expect(text, startsWith('New subscribers get a 7-day free trial'));
    expect(text, contains(r'After the trial, Chesera Pro is $99.00 per month, billed through Google Play'));
    expect(text, contains('charged when the trial ends'));
    expect(text, contains('Payments & subscriptions'));
    expect(text, isNot(contains('Apple')));
  });

  test('disclosure without a trial charges on purchase', () {
    final c = _catalog(trial: {'enabled': false});
    final ios = BillingCopy.disclosure(catalog: c, price: r'$99.00', isIOS: true);
    expect(ios, startsWith(r'Chesera Pro is $99.00 per month'));
    expect(ios, contains('when you confirm the purchase'));
    expect(ios, isNot(contains('trial')));
  });

  test('lead definition falls back when the catalog has none', () {
    final json = billingFixtureData('catalog')..remove('lead_definition');
    expect(
      BillingCopy.leadDefinition(BillingCatalog.fromJson(json)),
      BillingCopy.defaultLeadDefinition,
    );
  });
}
