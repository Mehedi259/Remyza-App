import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';
import 'message_model.dart';

/// Shared billing codes (backend iap plan §13.10). Kept as strings so a new
/// server value never breaks parsing.
class BillingCodes {
  BillingCodes._();

  // Credits and plan.
  static const insufficientCredits = 'insufficient_credits';
  static const subscriptionRequired = 'subscription_required';
  static const setupFeeRequired = 'setup_fee_required';
  static const numberNotReady = 'number_not_ready';

  /// 403 from number provisioning while the subscription is in its free
  /// trial: the number is set up after the first payment.
  static const numberRequiresPaidSubscription =
      'number_requires_paid_subscription';
  static const numberNotAvailableForTestPurchase =
      'number_not_available_for_test_purchase';

  // Purchases.
  static const purchaseOwnedByOtherAccount = 'purchase_owned_by_other_account';
  static const invalidPurchase = 'invalid_purchase';
  static const storeUnavailable = 'store_unavailable';
  static const purchasePending = 'purchase_pending';
  static const granted = 'granted';
  static const alreadyGranted = 'already_granted';
  static const grantedToOtherAccount = 'granted_to_other_account';
  static const testPurchaseNotEntitled = 'test_purchase_not_entitled';

  // Demo.
  static const demoUnavailable = 'demo_unavailable';
  static const businessProfileRequired = 'business_profile_required';

  // Other.
  static const rateLimited = 'rate_limited';

  // Subscription status (§13.6).
  static const statusNone = 'none';
  static const statusActive = 'active';
  static const statusGracePeriod = 'grace_period';
  static const statusBillingRetry = 'billing_retry';
  static const statusOnHold = 'on_hold';

  // Platforms.
  static const apple = 'apple';
  static const google = 'google';
}

String? _opt(dynamic value) {
  final s = value?.toString();
  return (s == null || s.isEmpty) ? null : s;
}

int? _optInt(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

// ─── Catalog (§13.1) ───────────────────────────────────────────────────────

/// A store product reference. The price is never taken from here; it always
/// comes from the store (`ProductDetails.price`).
class StoreProductRef {
  final String code;
  final String appleProductId;
  final String googleProductId;
  final String? googleBasePlanId;

  /// Google Play offer id of the free-trial offer on the base plan
  /// (e.g. `free-trial-7d`). Null when there is none.
  final String? googleTrialOfferId;

  /// Leads in a pack (the backend keeps the `credits` key).
  final int? credits;
  final String? badge;
  final String referencePriceUsd;

  const StoreProductRef({
    required this.code,
    required this.appleProductId,
    required this.googleProductId,
    this.googleBasePlanId,
    this.googleTrialOfferId,
    this.credits,
    this.badge,
    this.referencePriceUsd = '',
  });

  /// Store product ID for `apple` / `google`.
  String idFor(String platform) =>
      platform == BillingCodes.google ? googleProductId : appleProductId;

  factory StoreProductRef.fromJson(Map<String, dynamic> json) {
    final code = json.str('code');
    return StoreProductRef(
      code: code,
      appleProductId: _opt(json['apple_product_id']) ?? code,
      googleProductId: _opt(json['google_product_id']) ?? code,
      googleBasePlanId: _opt(json['google_base_plan_id']),
      googleTrialOfferId: _opt(json['google_trial_offer_id']),
      credits: _optInt(json['credits']),
      badge: _opt(json['badge']),
      referencePriceUsd: json.str('reference_price_usd'),
    );
  }
}

class SetupFeeConfig {
  final bool enabled;
  final StoreProductRef? product;

  const SetupFeeConfig({this.enabled = false, this.product});

  factory SetupFeeConfig.fromJson(Map<String, dynamic> json) => SetupFeeConfig(
    enabled: json.boolean('enabled'),
    product: json['product'] is Map
        ? StoreProductRef.fromJson(json.obj('product'))
        : null,
  );
}

class MarketingBadge {
  final bool enabled;
  final String text;

  const MarketingBadge({this.enabled = false, this.text = ''});

  bool get visible => enabled && text.isNotEmpty;

  factory MarketingBadge.fromJson(Map<String, dynamic> json) =>
      MarketingBadge(enabled: json.boolean('enabled'), text: json.str('text'));
}

class PlanInfo {
  final String code;
  final String name;
  final String description;
  final int monthlyCredits;
  final int dedicatedNumbers;
  final String billingPeriod;
  final List<String> features;
  final StoreProductRef product;
  final SetupFeeConfig setupFee;
  final MarketingBadge marketingBadge;

  const PlanInfo({
    required this.code,
    required this.name,
    required this.description,
    required this.monthlyCredits,
    required this.dedicatedNumbers,
    required this.billingPeriod,
    required this.features,
    required this.product,
    this.setupFee = const SetupFeeConfig(),
    this.marketingBadge = const MarketingBadge(),
  });

  /// The setup fee is charged only when it is ON and the product exists.
  bool get setupFeeOn => setupFee.enabled && setupFee.product != null;

  factory PlanInfo.fromJson(Map<String, dynamic> json) => PlanInfo(
    code: json.str('code'),
    name: json.str('name'),
    description: json.str('description'),
    monthlyCredits: json.integer('monthly_credits'),
    dedicatedNumbers: json.integer('dedicated_numbers'),
    billingPeriod: json.str('billing_period'),
    features: (json['features'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    product: StoreProductRef.fromJson(json.obj('product')),
    setupFee: SetupFeeConfig.fromJson(json.obj('setup_fee')),
    marketingBadge: MarketingBadge.fromJson(json.obj('marketing_badge')),
  );
}

class CreditCosts {
  final int smsOutboundPerSegment;
  final int smsInboundPerMessage;
  final String inboundChargeMode;
  final String segmentMode;
  final int mmsOutbound;
  final int mmsInbound;
  final int whatsappInboundConversation;
  final int whatsappOutboundConversation;
  final int whatsappWindowHours;
  final int emailOutbound;
  final int emailInbound;

  const CreditCosts({
    this.smsOutboundPerSegment = 1,
    this.smsInboundPerMessage = 1,
    this.inboundChargeMode = 'per_message',
    this.segmentMode = 'carrier',
    this.mmsOutbound = 3,
    this.mmsInbound = 3,
    this.whatsappInboundConversation = 1,
    this.whatsappOutboundConversation = 1,
    this.whatsappWindowHours = 24,
    this.emailOutbound = 0,
    this.emailInbound = 0,
  });

  factory CreditCosts.fromJson(Map<String, dynamic> json) => CreditCosts(
    smsOutboundPerSegment: json.integer('sms_outbound_per_segment'),
    smsInboundPerMessage: json.integer('sms_inbound_per_message'),
    inboundChargeMode: json.str('sms_inbound_charge_mode'),
    segmentMode: json.str('sms_segment_mode'),
    mmsOutbound: json.integer('mms_outbound'),
    mmsInbound: json.integer('mms_inbound'),
    whatsappInboundConversation: json.integer('whatsapp_inbound_conversation'),
    whatsappOutboundConversation: json.integer(
      'whatsapp_outbound_conversation',
    ),
    whatsappWindowHours: json.integer('whatsapp_window_hours'),
    emailOutbound: json.integer('email_outbound'),
    emailInbound: json.integer('email_inbound'),
  );
}

class RolloverInfo {
  final bool enabled;
  final int months;

  const RolloverInfo({this.enabled = false, this.months = 0});

  factory RolloverInfo.fromJson(Map<String, dynamic> json) => RolloverInfo(
    enabled: json.boolean('enabled'),
    months: json.integer('months'),
  );
}

/// Free trial offered with the subscription (store introductory offer).
class TrialConfig {
  final bool enabled;

  /// Leads included in the trial (the backend keeps the `credits` key).
  final int credits;

  /// Trial length in days (0 when the backend doesn't say).
  final int days;

  /// Whether a phone number is set up during the trial.
  final bool includesNumber;

  const TrialConfig({
    this.enabled = false,
    this.credits = 0,
    this.days = 0,
    this.includesNumber = false,
  });

  factory TrialConfig.fromJson(Map<String, dynamic> json) => TrialConfig(
    enabled: json.boolean('enabled'),
    credits: json.integer('credits'),
    days: json.integer('days'),
    includesNumber: json.boolean('includes_number'),
  );
}

class LegalLinks {
  final String termsUrl;
  final String privacyUrl;
  final String appleStandardEulaUrl;
  final String accountDeletionUrl;

  const LegalLinks({
    this.termsUrl = '',
    this.privacyUrl = '',
    this.appleStandardEulaUrl = '',
    this.accountDeletionUrl = '',
  });

  factory LegalLinks.fromJson(Map<String, dynamic> json) => LegalLinks(
    termsUrl: json.str('terms_url'),
    privacyUrl: json.str('privacy_url'),
    appleStandardEulaUrl: json.str('apple_standard_eula_url'),
    accountDeletionUrl: json.str('account_deletion_url'),
  );
}

/// `GET billing/catalog/`
class BillingCatalog {
  /// UUID sent as `applicationUserName` (Apple appAccountToken / Google
  /// obfuscatedAccountId). Never an email, phone or user id.
  final String billingAccountToken;
  final PlanInfo plan;
  final List<StoreProductRef> creditPacks;
  final CreditCosts creditCosts;
  final RolloverInfo rollover;
  final TrialConfig trial;
  final int lowBalanceThresholdPercent;
  final bool topupsRequireActiveSubscription;
  final String numberSetupEtaText;
  final int numberRetentionDaysAfterLapse;
  final LegalLinks legal;

  /// What one balance unit is: `lead` (default) or the legacy `credit`.
  final String unit;

  /// Server text explaining what counts as a lead (may be empty).
  final String leadDefinition;

  const BillingCatalog({
    required this.billingAccountToken,
    required this.plan,
    required this.creditPacks,
    this.creditCosts = const CreditCosts(),
    this.rollover = const RolloverInfo(),
    this.trial = const TrialConfig(),
    this.lowBalanceThresholdPercent = 20,
    this.topupsRequireActiveSubscription = true,
    this.numberSetupEtaText = '',
    this.numberRetentionDaysAfterLapse = 0,
    this.legal = const LegalLinks(),
    this.unit = 'lead',
    this.leadDefinition = '',
  });

  factory BillingCatalog.fromJson(Map<String, dynamic> json) => BillingCatalog(
    billingAccountToken: json.str('billing_account_token'),
    plan: PlanInfo.fromJson(json.obj('plan')),
    creditPacks: json
        .objList('credit_packs')
        .map(StoreProductRef.fromJson)
        .toList(),
    creditCosts: CreditCosts.fromJson(json.obj('credit_costs')),
    rollover: RolloverInfo.fromJson(json.obj('rollover')),
    trial: TrialConfig.fromJson(json.obj('trial')),
    lowBalanceThresholdPercent: json.integer('low_balance_threshold_percent'),
    topupsRequireActiveSubscription:
        json['topups_require_active_subscription'] == null
        ? true
        : json.boolean('topups_require_active_subscription'),
    numberSetupEtaText: json.str('number_setup_eta_text'),
    numberRetentionDaysAfterLapse: json.integer(
      'number_retention_days_after_lapse',
    ),
    legal: LegalLinks.fromJson(json.obj('legal')),
    unit: _opt(json['unit']) ?? 'lead',
    leadDefinition: json.str('lead_definition').trim(),
  );
}

// ─── Subscription (§13.6) ──────────────────────────────────────────────────

class SubscriptionStatusModel {
  final String status;
  final bool isEntitled;
  final String? platform;
  final String? productId;
  final String? planCode;
  final DateTime? currentPeriodStart;
  final DateTime? currentPeriodEnd;
  final bool willRenew;
  final DateTime? gracePeriodEndsAt;
  final bool isTest;
  final String? manageUrl;

  /// In the store's free-trial period (not charged yet).
  final bool isTrial;
  final DateTime? trialEndsAt;

  const SubscriptionStatusModel({
    this.status = BillingCodes.statusNone,
    this.isEntitled = false,
    this.platform,
    this.productId,
    this.planCode,
    this.currentPeriodStart,
    this.currentPeriodEnd,
    this.willRenew = false,
    this.gracePeriodEndsAt,
    this.isTest = false,
    this.manageUrl,
    this.isTrial = false,
    this.trialEndsAt,
  });

  static const none = SubscriptionStatusModel();

  /// Payment failed but the plan is still active (grace / billing retry) or
  /// paused by the store (account hold).
  bool get hasPaymentProblem =>
      status == BillingCodes.statusGracePeriod ||
      status == BillingCodes.statusBillingRetry ||
      status == BillingCodes.statusOnHold;

  /// Entitled but auto-renew is off: "Cancels on {date}".
  bool get isCanceling => isEntitled && !willRenew && !hasPaymentProblem;

  String get storeName =>
      platform == BillingCodes.google ? 'Google Play' : 'App Store';

  factory SubscriptionStatusModel.fromJson(Map<String, dynamic> json) =>
      SubscriptionStatusModel(
        status: _opt(json['status']) ?? BillingCodes.statusNone,
        isEntitled: json.boolean('is_entitled'),
        platform: _opt(json['platform']),
        productId: _opt(json['product_id']),
        planCode: _opt(json['plan_code']),
        currentPeriodStart: DateFormatter.parse(json['current_period_start']),
        currentPeriodEnd: DateFormatter.parse(json['current_period_end']),
        willRenew: json.boolean('will_renew'),
        gracePeriodEndsAt: DateFormatter.parse(json['grace_period_ends_at']),
        isTest: json.boolean('is_test'),
        manageUrl: _opt(json['manage_url']),
        isTrial: json.boolean('is_trial'),
        trialEndsAt: DateFormatter.parse(json['trial_ends_at']),
      );
}

// ─── Wallet (§13.2) ────────────────────────────────────────────────────────

class WalletBreakdown {
  final int currentMonth;
  final int rollover;
  final int trial;
  final int bonus;
  final int purchased;

  const WalletBreakdown({
    this.currentMonth = 0,
    this.rollover = 0,
    this.trial = 0,
    this.bonus = 0,
    this.purchased = 0,
  });

  factory WalletBreakdown.fromJson(Map<String, dynamic> json) =>
      WalletBreakdown(
        currentMonth: json.integer('current_month'),
        rollover: json.integer('rollover'),
        trial: json.integer('trial'),
        bonus: json.integer('bonus'),
        purchased: json.integer('purchased'),
      );
}

class CreditExpiry {
  final int credits;
  final DateTime? expiresAt;

  const CreditExpiry({required this.credits, this.expiresAt});

  factory CreditExpiry.fromJson(Map<String, dynamic> json) => CreditExpiry(
    credits: json.integer('credits'),
    expiresAt: DateFormatter.parse(json['expires_at']),
  );
}

class WalletTrial {
  final bool granted;
  final int creditsGranted;
  final bool demoAvailable;

  /// The free trial is running now.
  final bool active;
  final DateTime? endsAt;

  const WalletTrial({
    this.granted = false,
    this.creditsGranted = 0,
    this.demoAvailable = false,
    this.active = false,
    this.endsAt,
  });

  factory WalletTrial.fromJson(Map<String, dynamic> json) => WalletTrial(
    granted: json.boolean('granted'),
    creditsGranted: json.integer('credits_granted'),
    demoAvailable: json.boolean('demo_available'),
    active: json.boolean('active'),
    endsAt: DateFormatter.parse(json['ends_at']),
  );
}

class SetupFeeStatus {
  final bool required;
  final bool paid;

  const SetupFeeStatus({this.required = false, this.paid = false});

  bool get due => required && !paid;

  factory SetupFeeStatus.fromJson(Map<String, dynamic> json) => SetupFeeStatus(
    required: json.boolean('required'),
    paid: json.boolean('paid'),
  );
}

/// `GET billing/wallet/`
class WalletModel {
  final int balance;
  final WalletBreakdown breakdown;
  final CreditExpiry? nextExpiry;
  final int referenceAllowance;
  final int lowBalanceThreshold;
  final bool lowBalance;
  final bool canSend;
  final String? sendingBlockedReason;
  final String enforcementMode;
  final int pausedFollowups;
  final WalletTrial trial;
  final SetupFeeStatus setupFee;
  final SubscriptionStatusModel? subscription;

  /// People counted as leads in the current billing month; null when the
  /// backend doesn't send it.
  final int? leadsCountedThisPeriod;

  const WalletModel({
    required this.balance,
    this.breakdown = const WalletBreakdown(),
    this.nextExpiry,
    this.referenceAllowance = 0,
    this.lowBalanceThreshold = 0,
    this.lowBalance = false,
    this.canSend = true,
    this.sendingBlockedReason,
    this.enforcementMode = 'enforce',
    this.pausedFollowups = 0,
    this.trial = const WalletTrial(),
    this.setupFee = const SetupFeeStatus(),
    this.subscription,
    this.leadsCountedThisPeriod,
  });

  factory WalletModel.fromJson(Map<String, dynamic> json) => WalletModel(
    balance: json.integer('balance'),
    breakdown: WalletBreakdown.fromJson(json.obj('breakdown')),
    nextExpiry: json['next_expiry'] is Map
        ? CreditExpiry.fromJson(json.obj('next_expiry'))
        : null,
    referenceAllowance: json.integer('reference_allowance'),
    lowBalanceThreshold: json.integer('low_balance_threshold'),
    lowBalance: json.boolean('low_balance'),
    canSend: json['can_send'] == null ? true : json.boolean('can_send'),
    sendingBlockedReason: _opt(json['sending_blocked_reason']),
    enforcementMode: json.str('enforcement_mode'),
    pausedFollowups: json.integer('paused_followups'),
    trial: WalletTrial.fromJson(json.obj('trial')),
    setupFee: SetupFeeStatus.fromJson(json.obj('setup_fee')),
    subscription: json['subscription'] is Map
        ? SubscriptionStatusModel.fromJson(json.obj('subscription'))
        : null,
    leadsCountedThisPeriod: _optInt(json['leads_counted_this_period']),
  );
}

// ─── Ledger & usage (§13.3, §13.4) ─────────────────────────────────────────

class CreditTransactionModel {
  final String id;
  final String kind;
  final String status;
  final int amount;
  final int waived;
  final String? usageType;
  final String? purpose;
  final String description;
  final int balanceAfter;
  final DateTime? createdAt;

  const CreditTransactionModel({
    required this.id,
    required this.kind,
    this.status = '',
    required this.amount,
    this.waived = 0,
    this.usageType,
    this.purpose,
    this.description = '',
    this.balanceAfter = 0,
    this.createdAt,
  });

  bool get isCredit => amount > 0;

  /// History filter bucket: `purchases`, `usage` or `expired`.
  String get category {
    switch (kind) {
      case 'debit':
      case 'inbound_charge':
      case 'release':
        return 'usage';
      case 'expire':
      case 'revoke':
        return 'expired';
      default:
        return 'purchases';
    }
  }

  factory CreditTransactionModel.fromJson(Map<String, dynamic> json) =>
      CreditTransactionModel(
        id: json.str('id'),
        kind: json.str('kind'),
        status: json.str('status'),
        amount: json.integer('amount'),
        waived: json.integer('waived'),
        usageType: _opt(json['usage_type']),
        purpose: _opt(json['purpose']),
        description: json.str('description'),
        balanceAfter: json.integer('balance_after'),
        createdAt: DateFormatter.parse(json['created_at']),
      );
}

class UsageTotals {
  final int creditsUsed;
  final int creditsWaived;
  final int messagesSent;
  final int messagesReceived;

  const UsageTotals({
    this.creditsUsed = 0,
    this.creditsWaived = 0,
    this.messagesSent = 0,
    this.messagesReceived = 0,
  });

  factory UsageTotals.fromJson(Map<String, dynamic> json) => UsageTotals(
    creditsUsed: json.integer('credits_used'),
    creditsWaived: json.integer('credits_waived'),
    messagesSent: json.integer('messages_sent'),
    messagesReceived: json.integer('messages_received'),
  );
}

class UsageByType {
  final String usageType;
  final int count;
  final int units;
  final int credits;

  const UsageByType({
    required this.usageType,
    this.count = 0,
    this.units = 0,
    this.credits = 0,
  });

  String get label => usageTypeLabel(usageType);

  factory UsageByType.fromJson(Map<String, dynamic> json) => UsageByType(
    usageType: json.str('usage_type'),
    count: json.integer('count'),
    units: json.integer('units'),
    credits: json.integer('credits'),
  );
}

String usageTypeLabel(String usageType) {
  switch (usageType) {
    case 'sms_outbound':
      return 'SMS sent';
    case 'sms_inbound':
      return 'SMS received';
    case 'mms_outbound':
      return 'MMS sent';
    case 'mms_inbound':
      return 'MMS received';
    case 'whatsapp_conversation_inbound':
      return 'WhatsApp (customer-started)';
    case 'whatsapp_conversation_outbound':
      return 'WhatsApp (business-started)';
    case 'email_outbound':
      return 'Email sent';
    case 'email_inbound':
      return 'Email received';
    default:
      return usageType.replaceAll('_', ' ');
  }
}

/// `GET billing/usage/`
class UsageSummaryModel {
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final UsageTotals totals;
  final List<UsageByType> byType;

  const UsageSummaryModel({
    this.periodStart,
    this.periodEnd,
    this.totals = const UsageTotals(),
    this.byType = const [],
  });

  factory UsageSummaryModel.fromJson(Map<String, dynamic> json) {
    final period = json.obj('period');
    return UsageSummaryModel(
      periodStart: DateFormatter.parse(period['start']),
      periodEnd: DateFormatter.parse(period['end']),
      totals: UsageTotals.fromJson(json.obj('totals')),
      byType: json.objList('by_type').map(UsageByType.fromJson).toList(),
    );
  }
}

/// `POST billing/estimate/`
class CreditEstimate {
  final String channel;
  final String encoding;
  final int segments;
  final int credits;
  final bool whatsappWindowOpen;

  const CreditEstimate({
    required this.channel,
    required this.encoding,
    required this.segments,
    required this.credits,
    this.whatsappWindowOpen = false,
  });

  factory CreditEstimate.fromJson(Map<String, dynamic> json) => CreditEstimate(
    channel: json.str('channel'),
    encoding: json.str('encoding'),
    segments: json.integer('segments'),
    credits: json.integer('credits'),
    whatsappWindowOpen: json.boolean('whatsapp_window_open'),
  );
}

// ─── Purchase verification (§9) ────────────────────────────────────────────

class VerifyPurchaseRequest {
  final String platform;
  final String productId;
  final String verificationData;
  final String? transactionId;

  /// `purchase` · `restore` · `replay`
  final String source;

  const VerifyPurchaseRequest({
    required this.platform,
    required this.productId,
    required this.verificationData,
    this.transactionId,
    this.source = 'purchase',
  });

  /// `transaction_id` is omitted when unknown (Google pending purchases):
  /// the backend accepts blank or missing, but rejects null.
  Map<String, dynamic> toItemJson() => {
    'product_id': productId,
    'verification_data': verificationData,
    if (transactionId != null && transactionId!.isNotEmpty)
      'transaction_id': transactionId,
  };

  Map<String, dynamic> toJson() => {
    'platform': platform,
    ...toItemJson(),
    'source': source,
  };
}

/// What the app must do with the store transaction after verifying.
enum VerifyOutcome {
  /// The backend answered for good (200 / 409 / 422): finish if told to.
  finished,

  /// 202: payment pending; wait for the next store event.
  pending,

  /// 503, timeout or offline: do NOT finish; retry later.
  retry,
}

class VerifyResult {
  final VerifyOutcome outcome;
  final String code;
  final String state;
  final String? kind;
  final int creditsGranted;
  final bool finishTransaction;
  final bool storeFinalized;
  final String? message;
  final WalletModel? wallet;
  final SubscriptionStatusModel? subscription;

  const VerifyResult({
    required this.outcome,
    this.code = '',
    this.state = '',
    this.kind,
    this.creditsGranted = 0,
    this.finishTransaction = false,
    this.storeFinalized = false,
    this.message,
    this.wallet,
    this.subscription,
  });

  /// The purchase ended up credited to the caller.
  bool get isSuccess =>
      outcome == VerifyOutcome.finished &&
      (state == BillingCodes.granted || state == BillingCodes.alreadyGranted);

  bool get isSubscription => kind == 'subscription';

  const VerifyResult.retry() : this(outcome: VerifyOutcome.retry);

  /// Parses a verify body (`{success, code?, message?, data: {...}}`) or one
  /// sync `results[]` item (the item itself).
  factory VerifyResult.fromJson(
    Map<String, dynamic> json, {
    required VerifyOutcome outcome,
  }) {
    final data = json['data'] is Map ? json.obj('data') : json;
    final state = _opt(data['state']) ?? _opt(json['code']) ?? '';
    return VerifyResult(
      outcome: outcome,
      code: _opt(json['code']) ?? state,
      state: state,
      kind: _opt(data['kind']),
      creditsGranted: data.integer('credits_granted'),
      // Default to finishing on a definitive answer if the flag is missing.
      finishTransaction: data['finish_transaction'] == null
          ? outcome == VerifyOutcome.finished
          : data.boolean('finish_transaction'),
      storeFinalized: data.boolean('store_finalized'),
      message: _opt(json['message']),
      wallet: data['wallet'] is Map
          ? WalletModel.fromJson(data.obj('wallet'))
          : null,
      subscription: data['subscription'] is Map
          ? SubscriptionStatusModel.fromJson(data.obj('subscription'))
          : null,
    );
  }
}

/// `POST billing/purchases/sync/`
class SyncResult {
  final List<VerifyResult> results;
  final WalletModel? wallet;
  final SubscriptionStatusModel? subscription;

  const SyncResult({required this.results, this.wallet, this.subscription});
}

// ─── Demo (§13.8) ──────────────────────────────────────────────────────────

class DemoStartResult {
  final bool sent;
  final String to;
  final int creditsCharged;
  final String? demoLeadId;
  final WalletModel? wallet;

  const DemoStartResult({
    required this.sent,
    this.to = '',
    this.creditsCharged = 0,
    this.demoLeadId,
    this.wallet,
  });

  factory DemoStartResult.fromJson(Map<String, dynamic> json) =>
      DemoStartResult(
        sent: json.boolean('sent'),
        to: json.str('to'),
        creditsCharged: json.integer('credits_charged'),
        demoLeadId: _opt(json['demo_lead_id']),
        wallet: json['wallet'] is Map
            ? WalletModel.fromJson(json.obj('wallet'))
            : null,
      );
}

class DemoSendResult {
  final MessageModel message;
  final int creditsCharged;
  final WalletModel? wallet;

  const DemoSendResult({
    required this.message,
    this.creditsCharged = 0,
    this.wallet,
  });
}

// ─── `me/plan-and-progress/` addition (§13.9) ──────────────────────────────

class BillingSnapshot {
  final int balance;
  final bool lowBalance;
  final bool canSend;
  final String? sendingBlockedReason;
  final SubscriptionStatusModel? subscription;

  const BillingSnapshot({
    this.balance = 0,
    this.lowBalance = false,
    this.canSend = true,
    this.sendingBlockedReason,
    this.subscription,
  });

  factory BillingSnapshot.fromJson(Map<String, dynamic> json) =>
      BillingSnapshot(
        balance: json.integer('balance'),
        lowBalance: json.boolean('low_balance'),
        canSend: json['can_send'] == null ? true : json.boolean('can_send'),
        sendingBlockedReason: _opt(json['sending_blocked_reason']),
        subscription: json['subscription'] is Map
            ? SubscriptionStatusModel.fromJson(json.obj('subscription'))
            : null,
      );
}
