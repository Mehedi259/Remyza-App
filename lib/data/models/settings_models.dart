import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';
import 'billing_models.dart';

/// `/me/business-settings/` — AI auto-reply behaviour for the business.
class BusinessSettingsModel {
  final String replyTone; // professional | friendly | casual
  final bool autoReplyEnabled;
  final int replySpeed;
  final bool autoFollowUp;
  final bool autoWelcomeMessageEnabled;

  const BusinessSettingsModel({
    this.replyTone = 'friendly',
    this.autoReplyEnabled = false,
    this.replySpeed = 0,
    this.autoFollowUp = false,
    this.autoWelcomeMessageEnabled = false,
  });

  factory BusinessSettingsModel.fromJson(Map<String, dynamic> json) =>
      BusinessSettingsModel(
        replyTone: json.str('reply_tone'),
        autoReplyEnabled: json.boolean('auto_reply_enabled'),
        replySpeed: json.integer('reply_speed'),
        autoFollowUp: json.boolean('auto_follow_up'),
        autoWelcomeMessageEnabled: json.boolean('auto_welcome_message_enabled'),
      );
}

/// `/me/notification-settings/current/`
class NotificationSettingsModel {
  final bool allNotification;
  final bool push;
  final bool email;
  final bool sms;
  final bool instantLeadAlert;
  final bool weeklyPerformanceReport;

  const NotificationSettingsModel({
    this.allNotification = false,
    this.push = false,
    this.email = false,
    this.sms = false,
    this.instantLeadAlert = false,
    this.weeklyPerformanceReport = false,
  });

  factory NotificationSettingsModel.fromJson(Map<String, dynamic> json) =>
      NotificationSettingsModel(
        allNotification: json.boolean('all_notification'),
        push: json.boolean('push_notification_enabled'),
        email: json.boolean('email_alert_enabled'),
        sms: json.boolean('sms_alert_enabled'),
        instantLeadAlert: json.boolean('instant_lead_alert'),
        weeklyPerformanceReport: json.boolean('weekly_performance_report'),
      );
}

class WelcomePreset {
  final String key; // professional | friendly | casual
  final String label;
  final String subject;
  final String message;
  final String tone;

  const WelcomePreset({
    required this.key,
    required this.label,
    required this.subject,
    required this.message,
    required this.tone,
  });

  factory WelcomePreset.fromJson(Map<String, dynamic> json) => WelcomePreset(
    key: json.str('key'),
    label: json.str('label'),
    subject: json.str('subject'),
    message: json.str('message'),
    tone: json.str('tone'),
  );
}

/// `GET /welcome-message/`: available presets plus the current selection.
class WelcomeMessageState {
  final List<WelcomePreset> templates;
  final String? selectedKey;
  final String? selectedMessage;

  const WelcomeMessageState({
    this.templates = const [],
    this.selectedKey,
    this.selectedMessage,
  });

  factory WelcomeMessageState.fromJson(Map<String, dynamic> json) {
    final selected = json['selected'] is Map ? json.obj('selected') : null;
    return WelcomeMessageState(
      templates: json.objList('templates').map(WelcomePreset.fromJson).toList(),
      selectedKey: selected?.str('template'),
      selectedMessage: selected?.str('message'),
    );
  }
}

/// `/me/chesera-number/`
class CheseraNumberModel {
  final bool assigned;
  final String? phoneNumber;
  final String status; // assigned | pending | needs_attention
  final String message;
  final bool smsRcsActive;
  final String? qrPayload;
  final String? qrCodeBase64;

  const CheseraNumberModel({
    this.assigned = false,
    this.phoneNumber,
    this.status = 'pending',
    this.message = '',
    this.smsRcsActive = false,
    this.qrPayload,
    this.qrCodeBase64,
  });

  factory CheseraNumberModel.fromJson(Map<String, dynamic> json) =>
      CheseraNumberModel(
        assigned: json.boolean('assigned'),
        phoneNumber: _nullable(json['phone_number']),
        status: json.str('status'),
        message: json.str('message'),
        smsRcsActive: json.boolean('sms_rcs_active'),
        qrPayload: _nullable(json['qr_payload']),
        qrCodeBase64: _nullable(json['qr_code_base64']),
      );
}

class ProgressStep {
  final String key;
  final String title;
  final String description;
  final String status;
  final bool completed;

  const ProgressStep({
    required this.key,
    required this.title,
    required this.description,
    required this.status,
    required this.completed,
  });

  factory ProgressStep.fromJson(Map<String, dynamic> json) => ProgressStep(
    key: json.str('key'),
    title: json.str('title'),
    description: json.str('description'),
    status: json.str('status'),
    completed: json.boolean('completed'),
  );
}

/// `/me/plan-and-progress/`
class PlanProgressModel {
  final bool hasActiveSubscription;
  final String planType;
  final DateTime? expiresAt;
  final String? amount;
  final String currencyCode;
  final String activationStatus;
  final String activationMessage;
  final int percentage;
  final int completedSteps;
  final int totalSteps;
  final List<ProgressStep> steps;
  final bool complianceReady;
  final Map<String, String> complianceMessages;
  final String? profileId;
  final String? profileStatus;
  final String? campaignStatus;
  final String whatsappStatus;
  final String whatsappMessage;
  final String? numberPhone;
  final String numberMessage;

  /// Credits/subscription snapshot (backend iap plan §13.9); null on older
  /// backends.
  final BillingSnapshot? billing;

  const PlanProgressModel({
    this.hasActiveSubscription = false,
    this.planType = '',
    this.expiresAt,
    this.amount,
    this.currencyCode = '',
    this.activationStatus = '',
    this.activationMessage = '',
    this.percentage = 0,
    this.completedSteps = 0,
    this.totalSteps = 0,
    this.steps = const [],
    this.complianceReady = false,
    this.complianceMessages = const {},
    this.profileId,
    this.profileStatus,
    this.campaignStatus,
    this.whatsappStatus = 'not_connected',
    this.whatsappMessage = '',
    this.numberPhone,
    this.numberMessage = '',
    this.billing,
  });

  bool get hasSenderProfile => (profileId ?? '').isNotEmpty;
  bool get hasCampaign => (campaignStatus ?? '').isNotEmpty;

  factory PlanProgressModel.fromJson(Map<String, dynamic> json) {
    final activation = json.obj('messaging_activation');
    final progress = json.obj('progress');
    final compliance = json.obj('sentdm_compliance');
    final profile = json['sentdm_profile'] is Map ? json.obj('sentdm_profile') : null;
    final campaign = json['sentdm_campaign'] is Map ? json.obj('sentdm_campaign') : null;
    final whatsapp = json.obj('whatsapp');
    final number = json.obj('sentdm_number');
    final subscription = json.obj('active_subscription');
    final messages = compliance.obj('messages');

    return PlanProgressModel(
      hasActiveSubscription: json.boolean('has_active_subscription'),
      planType: _firstOrSelf(json['plan_type']) ?? subscription.str('plan_type'),
      expiresAt: DateFormatter.parse(
        _firstOrSelf(json['expires_at']) ?? subscription['expiry_date'],
      ),
      amount: _nullable(subscription['amount']),
      currencyCode: subscription.str('currency_code'),
      activationStatus: activation.str('status'),
      activationMessage: activation.str('message'),
      percentage: progress.integer('percentage'),
      completedSteps: progress.integer('completed_steps'),
      totalSteps: progress.integer('total_steps'),
      steps: progress.objList('steps').map(ProgressStep.fromJson).toList(),
      complianceReady: compliance.boolean('ready'),
      complianceMessages: {
        for (final e in messages.entries) e.key: e.value.toString(),
      },
      profileId: _nullable(profile?['profile_id']),
      profileStatus: _nullable(profile?['status']),
      campaignStatus: _nullable(campaign?['status']),
      whatsappStatus: whatsapp.str('status'),
      whatsappMessage: whatsapp.str('message'),
      numberPhone: _nullable(number['phone_number']),
      numberMessage: number.str('message'),
      billing: json['billing'] is Map
          ? BillingSnapshot.fromJson(json.obj('billing'))
          : null,
    );
  }
}

class FaqModel {
  final String id;
  final String question;
  final String answer;

  const FaqModel({required this.id, required this.question, required this.answer});

  factory FaqModel.fromJson(Map<String, dynamic> json) => FaqModel(
    id: json.str('id'),
    question: json.str('question'),
    answer: json.str('answer'),
  );
}

String? _nullable(dynamic value) {
  final s = value?.toString();
  return (s == null || s.isEmpty) ? null : s;
}

/// `GET /me/` serialises `plan_type` / `expires_at` as one-element arrays
/// (backend trailing-comma bug), so accept both forms.
String? _firstOrSelf(dynamic value) {
  if (value is List) return value.isEmpty ? null : _nullable(value.first);
  return _nullable(value);
}
