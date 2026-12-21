import '../../../data/models/billing_models.dart';

/// Store-policy copy built from the catalog so the admin can change numbers
/// without an app update. Prices are always the store's localized string.
///
/// The balance unit is a "lead": one person who messages the business,
/// counted once per billing month however many messages they send.
class BillingCopy {
  BillingCopy._();

  static String plural(int n, String one, [String? many]) =>
      n == 1 ? '${fmt(n)} $one' : '${fmt(n)} ${many ?? '${one}s'}';

  static String leads(int n) => plural(n, 'lead');

  static String numbers(int n) =>
      n == 1 ? '1 phone number' : '${fmt(n)} phone numbers';

  /// Used when the catalog has no `lead_definition`.
  static const defaultLeadDefinition =
      'A lead is one person who messages you. Each person counts once per '
      'billing month, whether they send 2 messages or 50.';

  static String leadDefinition(BillingCatalog catalog) =>
      catalog.leadDefinition.isNotEmpty
      ? catalog.leadDefinition
      : defaultLeadDefinition;

  /// "500 leads every month", "1 phone number", "All features".
  static List<String> planFeatures(PlanInfo plan) => [
    '${leads(plan.monthlyCredits)} every month',
    numbers(plan.dedicatedNumbers),
    'All features',
  ];

  static String rolloverLine(RolloverInfo rollover) =>
      rollover.enabled && rollover.months > 0
      ? 'Unused monthly leads roll over for ${plural(rollover.months, 'month')}, then expire.'
      : 'Your monthly leads reset every month.';

  /// Plan-specific reset line ("Your 500 monthly leads reset every month.").
  static String resetLine(BillingCatalog catalog) =>
      catalog.rollover.enabled && catalog.rollover.months > 0
      ? rolloverLine(catalog.rollover)
      : 'Your ${fmt(catalog.plan.monthlyCredits)} monthly leads reset every month.';

  static const topupNeverExpires =
      'Extra leads never expire and are used only after your monthly leads run out.';

  static String extraLeadsLine(int monthly) =>
      'Extra leads never expire and are used after your monthly ${fmt(monthly)}.';

  /// True when the catalog offers a free trial with a known length.
  static bool hasTrial(BillingCatalog catalog) =>
      catalog.trial.enabled && catalog.trial.days > 0;

  static String trialDays(TrialConfig trial) =>
      '${trial.days > 0 ? trial.days : 7}-day';

  /// Primary paywall button.
  static String subscribeLabel(BillingCatalog catalog, String? price) {
    if (hasTrial(catalog)) {
      return 'Start ${trialDays(catalog.trial)} free trial';
    }
    return price == null ? 'Subscribe' : 'Subscribe for $price/month';
  }

  /// "7 days free with 50 leads. Your phone number is set up after your
  /// first payment."
  static String trialLine(BillingCatalog catalog) {
    final trial = catalog.trial;
    final days = plural(trial.days > 0 ? trial.days : 7, 'day');
    final withLeads = trial.credits > 0 ? ' with ${leads(trial.credits)}' : '';
    final number = trial.includesNumber
        ? ''
        : ' Your phone number is set up after your first payment.';
    return '$days free$withLeads.$number';
  }

  static const outOfLeadsMessage =
      "Messages from new people still arrive and are saved, but the AI won't "
      "reply to them or follow up until you add more leads. People you've "
      'already heard from this month keep working as normal.';

  static const numberAfterTrial =
      'Your phone number is set up after your free trial ends and your first '
      'payment goes through.';

  static String etaLine(BillingCatalog catalog) {
    final eta = catalog.numberSetupEtaText.trim();
    if (eta.isEmpty) {
      return 'Your phone number is usually ready within 1–3 business days.';
    }
    return 'Your phone number: ${eta[0].toLowerCase()}${eta.substring(1)}.';
  }

  /// Apple 3.1.2(c) / Schedule 2 and Google Subscriptions policy disclosure.
  /// The store decides trial eligibility, so the trial is described as
  /// "New subscribers get…" (a returning user is charged right away).
  static String disclosure({
    required BillingCatalog catalog,
    required String price,
    required bool isIOS,
  }) {
    final plan = catalog.plan;
    final trial = catalog.trial;
    final includes =
        '${leads(plan.monthlyCredits)} every month and ${numbers(plan.dedicatedNumbers)}';
    final tail = '${resetLine(catalog)} $topupNeverExpires';
    final withTrial = hasTrial(catalog);
    final trialLeads = trial.credits > 0
        ? ' that includes ${leads(trial.credits)}'
        : '';
    final trialText = withTrial
        ? 'New subscribers get a ${trialDays(trial)} free trial$trialLeads'
              '${trial.includesNumber ? '' : ' (your phone number is set up after your first payment)'}. '
        : '';
    if (isIOS) {
      final after = withTrial ? 'After the trial, ' : '';
      final charge = withTrial
          ? 'Payment is charged to your Apple Account when the trial ends, '
                'unless you cancel at least 24 hours before it ends.'
          : 'Payment is charged to your Apple Account when you confirm the purchase.';
      return '$trialText$after${plan.name} is $price per month and includes $includes. '
          '$charge '
          'The subscription renews automatically every month at $price unless you turn off '
          'auto-renew at least 24 hours before the end of the current period; your account is '
          'charged for renewal within 24 hours before the period ends. Manage or cancel anytime '
          'in your App Store account settings. $tail';
    }
    final after = withTrial
        ? 'After the trial, ${plan.name} is $price per month, billed through Google Play '
              'every month until you cancel. Your account is charged when the trial ends unless '
              'you cancel before then.'
        : '${plan.name} is $price per month, billed through Google Play every month until you '
              'cancel.';
    return '$trialText$after Includes $includes. Cancel anytime in Google Play → Payments & '
        'subscriptions → Subscriptions; you keep access until the end of the paid period. $tail';
  }

  static String fmt(int n) => n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
}
