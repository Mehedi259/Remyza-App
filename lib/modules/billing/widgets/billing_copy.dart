import '../../../data/models/billing_models.dart';

/// Store-policy copy built from the catalog so the admin can change numbers
/// without an app update. Prices are always the store's localized string.
class BillingCopy {
  BillingCopy._();

  static String plural(int n, String one, [String? many]) =>
      n == 1 ? '$n $one' : '$n ${many ?? '${one}s'}';

  static String numbers(int n) =>
      n == 1 ? '1 dedicated number' : '$n dedicated numbers';

  static String rolloverLine(RolloverInfo rollover) =>
      rollover.enabled && rollover.months > 0
      ? 'Unused monthly credits roll over for ${plural(rollover.months, 'month')}, then expire.'
      : 'Unused monthly credits expire at the end of each billing period.';

  static const topupNeverExpires = 'Top-up credits never expire.';

  static String etaLine(BillingCatalog catalog) {
    final eta = catalog.numberSetupEtaText.trim();
    if (eta.isEmpty) {
      return 'Your dedicated number is usually ready within 1–3 business days.';
    }
    return 'Your dedicated number: ${eta[0].toLowerCase()}${eta.substring(1)}.';
  }

  /// Apple 3.1.2(c) / Schedule 2 and Google Subscriptions policy disclosure.
  static String disclosure({
    required BillingCatalog catalog,
    required String price,
    required bool isIOS,
  }) {
    final plan = catalog.plan;
    final includes =
        '${_fmt(plan.monthlyCredits)} credits each month and ${numbers(plan.dedicatedNumbers)}';
    final tail = '${rolloverLine(catalog.rollover)} $topupNeverExpires';
    if (isIOS) {
      return '${plan.name} is $price per month and includes $includes. '
          'Payment is charged to your Apple Account when you confirm the purchase. '
          'The subscription renews automatically every month at $price unless you turn off '
          'auto-renew at least 24 hours before the end of the current period; your account is '
          'charged for renewal within 24 hours before the period ends. Manage or cancel anytime '
          'in your App Store account settings. $tail';
    }
    return '${plan.name} is $price per month, billed through Google Play every month until you '
        'cancel. Includes $includes. Cancel anytime in Google Play → Payments & subscriptions → '
        'Subscriptions; you keep access until the end of the paid period. $tail';
  }

  static String _fmt(int n) => n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
}
