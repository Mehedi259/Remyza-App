import 'dart:io';

import '../../data/models/settings_models.dart';
import '../../data/models/user_model.dart';

abstract class ISettingsRepository {
  // ─── Current user ────────────────────────────────────────────────────────
  Future<UserModel> getMe();
  Future<UserModel> updateMe(Map<String, String> fields, {File? profilePicture});
  Future<CheseraNumberModel> getCheseraNumber();
  Future<PlanProgressModel> getPlanAndProgress();

  // ─── AI reply settings ───────────────────────────────────────────────────
  Future<BusinessSettingsModel> getBusinessSettings();
  Future<BusinessSettingsModel> updateBusinessSettings(Map<String, dynamic> fields);

  // ─── Notification preferences ────────────────────────────────────────────
  Future<NotificationSettingsModel> getNotificationSettings();
  Future<NotificationSettingsModel> setAllNotifications(bool enabled);

  /// [field] is one of `push_notification_enabled`, `email_alert_enabled`,
  /// `sms_alert_enabled`, `instant_lead_alert`, `weekly_performance_report`.
  Future<NotificationSettingsModel> toggleNotification(String field, bool value);

  // ─── Welcome message presets ─────────────────────────────────────────────
  Future<WelcomeMessageState> getWelcomeMessage();
  Future<void> selectWelcomeTemplate(String templateKey);

  // ─── AI helper ───────────────────────────────────────────────────────────
  Future<String> structureMessage({required String tone, required String message});

  // ─── Support & legal ─────────────────────────────────────────────────────
  Future<List<FaqModel>> getFaqs();

  /// HTML content, or `null` when nothing is published.
  Future<String?> getTerms();
  Future<String?> getPrivacy();
  Future<void> submitFeedback({
    required String subject,
    required String email,
    required String message,
    File? attachment,
  });
}
