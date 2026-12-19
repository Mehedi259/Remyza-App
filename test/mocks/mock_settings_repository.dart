import 'dart:io';

import 'package:remyza/core/interfaces/i_settings_repository.dart';
import 'package:remyza/data/models/settings_models.dart';
import 'package:remyza/data/models/user_model.dart';

import '../helpers/fake_data_factory.dart';

class MockSettingsRepository implements ISettingsRepository {
  BusinessSettingsModel businessSettings = const BusinessSettingsModel(
    replyTone: 'friendly',
    autoReplyEnabled: true,
    replySpeed: 60,
    autoFollowUp: true,
  );
  NotificationSettingsModel notificationSettings = const NotificationSettingsModel(
    allNotification: true,
    push: true,
    email: true,
    instantLeadAlert: true,
    weeklyPerformanceReport: true,
  );
  String? selectedTemplate;
  final List<String> feedbackSubjects = [];

  @override
  Future<UserModel> getMe() async => FakeData.user;

  @override
  Future<UserModel> updateMe(Map<String, String> fields, {File? profilePicture}) async =>
      UserModel.fromJson({...FakeData.userJson, ...fields});

  @override
  Future<CheseraNumberModel> getCheseraNumber() async => CheseraNumberModel.fromJson(const {
    'assigned': true,
    'phone_number': '+15550147382',
    'status': 'assigned',
    'message': 'Messaging number assigned.',
    'sms_rcs_active': true,
    'qr_payload': 'sms:+15550147382',
    'qr_code_base64': null,
  });

  @override
  Future<PlanProgressModel> getPlanAndProgress() async => PlanProgressModel.fromJson(const {
    'has_active_subscription': true,
    'plan_type': 'paid',
    'expires_at': '2026-11-19T00:00:00Z',
    'sentdm_compliance': {'ready': true, 'missing_fields': [], 'messages': {}},
    'sentdm_profile': {'profile_id': 'sp_abc123', 'status': 'processing'},
    'messaging_activation': {
      'status': 'campaign_required',
      'message': 'Submit your 10DLC campaign.',
    },
    'progress': {
      'total_steps': 6,
      'completed_steps': 3,
      'percentage': 50,
      'steps': [
        {'title': 'Subscription Active', 'completed': true, 'key': 'subscription', 'status': 'active'},
        {'title': '10DLC Campaign Submitted', 'completed': false, 'key': 'sentdm_campaign', 'status': 'missing'},
      ],
    },
  });

  @override
  Future<BusinessSettingsModel> getBusinessSettings() async => businessSettings;

  @override
  Future<BusinessSettingsModel> updateBusinessSettings(Map<String, dynamic> fields) async {
    final s = businessSettings;
    businessSettings = BusinessSettingsModel(
      replyTone: fields['reply_tone'] as String? ?? s.replyTone,
      autoReplyEnabled: fields['auto_reply_enabled'] as bool? ?? s.autoReplyEnabled,
      replySpeed: fields['reply_speed'] as int? ?? s.replySpeed,
      autoFollowUp: fields['auto_follow_up'] as bool? ?? s.autoFollowUp,
      autoWelcomeMessageEnabled:
          fields['auto_welcome_message_enabled'] as bool? ?? s.autoWelcomeMessageEnabled,
    );
    return businessSettings;
  }

  @override
  Future<NotificationSettingsModel> getNotificationSettings() async => notificationSettings;

  @override
  Future<NotificationSettingsModel> setAllNotifications(bool enabled) async =>
      notificationSettings = NotificationSettingsModel(
        allNotification: enabled,
        push: enabled,
        email: enabled,
        sms: enabled,
        instantLeadAlert: enabled,
        weeklyPerformanceReport: enabled,
      );

  @override
  Future<NotificationSettingsModel> toggleNotification(String field, bool value) async =>
      notificationSettings;

  @override
  Future<WelcomeMessageState> getWelcomeMessage() async => WelcomeMessageState.fromJson(const {
    'templates': [
      {'key': 'professional', 'label': 'Professional', 'message': 'Hello [Name], this is [Business Name].'},
      {'key': 'friendly', 'label': 'Friendly', 'message': 'Hi [Name], thanks for reaching out.'},
      {'key': 'casual', 'label': 'Casual', 'message': 'Hey [Name], you reached us.'},
    ],
    'selected': null,
  });

  @override
  Future<void> selectWelcomeTemplate(String templateKey) async => selectedTemplate = templateKey;

  @override
  Future<String> structureMessage({required String tone, required String message}) async =>
      '[$tone] $message';

  @override
  Future<List<FaqModel>> getFaqs() async => const [];

  @override
  Future<String?> getTerms() async => null;

  @override
  Future<String?> getPrivacy() async => null;

  @override
  Future<void> submitFeedback({
    required String subject,
    required String email,
    required String message,
    File? attachment,
  }) async => feedbackSubjects.add(subject);
}
