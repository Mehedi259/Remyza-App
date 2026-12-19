import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/settings_models.dart';
import '../../../data/models/user_model.dart';

class SettingsController extends GetxController {
  final ISettingsRepository _repository = Get.find<ISettingsRepository>();
  final SessionService _session = Get.find<SessionService>();

  /// Signed-in user; shared with the profile screen so edits show up here.
  Rxn<UserModel> get user => _session.user;

  /// Assigned SMS number, or null while loading / not assigned.
  final RxnString smsNumber = RxnString();

  /// Plan badge label ("Free", "Pro", …), or null while loading.
  final RxnString planLabel = RxnString();

  final isNotificationsEnabled = true.obs;
  final isAutoReplyEnabled = true.obs;
  final isAutoWelcomeEnabled = false.obs;

  // New AI Settings state variables
  final selectedTone = 'Friendly'.obs; // 'Professional', 'Friendly', 'Casual'
  final selectedReplySpeed =
      'Within 1 min'.obs; // 'Instant', 'Within 1 min', 'Within 5 min'
  // TODO(api): no backend field for AI personality; kept local.
  final aiPersonality =
      0.5.obs; // Slider value between 0.0 (Formal) and 1.0 (Conversational)
  final isFollowUpAutomationEnabled = true.obs;

  /// Reply speed labels ↔ `reply_speed` seconds (unit unconfirmed by the
  /// backend; seconds assumed).
  static const Map<String, int> _replySpeeds = {
    'Instant': 0,
    'Within 1 min': 60,
    'Within 5 min': 300,
  };

  @override
  void onInit() {
    super.onInit();
    loadSettings();
  }

  Future<void> loadSettings() async {
    await Future.wait([
      _session.loadMe(),
      _loadSmsNumber(),
      _loadPlan(),
      _loadPreferences(),
    ]);
  }

  Future<void> _loadSmsNumber() async {
    try {
      final number = await _repository.getCheseraNumber();
      smsNumber.value = number.phoneNumber ?? 'Not assigned';
    } catch (e) {
      Get.log('Error loading SMS number: $e');
    }
  }

  /// Plan label from the billing subscription (source of truth); the old
  /// `plan_type` field is only a fallback for backends without billing.
  Future<void> _loadPlan() async {
    final credits = Get.isRegistered<CreditsService>()
        ? Get.find<CreditsService>()
        : null;
    if (credits != null) {
      _planWorker ??= everAll([
        credits.subscription,
        credits.catalog,
      ], (_) => _applyBillingLabel(credits));
      await credits.refreshAll();
      if (_applyBillingLabel(credits)) return;
    }
    try {
      final plan = await _repository.getPlanAndProgress();
      final type = plan.planType;
      planLabel.value = !plan.hasActiveSubscription
          ? 'Free'
          : type.isEmpty
          ? 'Paid'
          : '${type[0].toUpperCase()}${type.substring(1)}';
    } catch (e) {
      Get.log('Error loading plan: $e');
    }
  }

  Worker? _planWorker;

  bool _applyBillingLabel(CreditsService credits) {
    final sub = credits.subscription.value;
    if (sub == null) return false;
    planLabel.value = sub.isEntitled
        ? (credits.catalog.value?.plan.name ?? 'Pro')
        : (credits.isTrial ? 'Starter' : 'Free');
    return true;
  }

  @override
  void onClose() {
    _planWorker?.dispose();
    super.onClose();
  }

  Future<void> _loadPreferences() async {
    try {
      _apply(await _repository.getBusinessSettings());
    } catch (e) {
      Get.log('Error loading business settings: $e');
    }
    try {
      final prefs = await _repository.getNotificationSettings();
      isNotificationsEnabled.value = prefs.allNotification;
    } catch (e) {
      Get.log('Error loading notification settings: $e');
    }
  }

  void _apply(BusinessSettingsModel settings) {
    final tone = settings.replyTone;
    if (tone.isNotEmpty) {
      selectedTone.value = '${tone[0].toUpperCase()}${tone.substring(1)}';
    }
    isAutoReplyEnabled.value = settings.autoReplyEnabled;
    isFollowUpAutomationEnabled.value = settings.autoFollowUp;
    isAutoWelcomeEnabled.value = settings.autoWelcomeMessageEnabled;
    selectedReplySpeed.value = _replySpeeds.entries
        .lastWhere(
          (e) => settings.replySpeed >= e.value,
          orElse: () => _replySpeeds.entries.first,
        )
        .key;
  }

  /// Optimistically updates [field], saves it, and rolls back on failure.
  Future<void> _save<T>(Rx<T> field, T value, Map<String, dynamic> body) async {
    final previous = field.value;
    field.value = value;
    try {
      _apply(await _repository.updateBusinessSettings(body));
    } on ApiException catch (e) {
      field.value = previous;
      SnackbarHelper.showError(e.message);
    }
  }

  Future<void> toggleNotifications(bool value) async {
    final previous = isNotificationsEnabled.value;
    isNotificationsEnabled.value = value;
    try {
      final prefs = await _repository.setAllNotifications(value);
      isNotificationsEnabled.value = prefs.allNotification;
    } on ApiException catch (e) {
      isNotificationsEnabled.value = previous;
      SnackbarHelper.showError(e.message);
    }
  }

  void toggleAutoReply(bool value) =>
      _save(isAutoReplyEnabled, value, {'auto_reply_enabled': value});

  void toggleAutoWelcome(bool value) => _save(isAutoWelcomeEnabled, value, {
    'auto_welcome_message_enabled': value,
  });

  void setSelectedTone(String tone) =>
      _save(selectedTone, tone, {'reply_tone': tone.toLowerCase()});

  void setSelectedReplySpeed(String speed) => _save(selectedReplySpeed, speed, {
    'reply_speed': _replySpeeds[speed] ?? 0,
  });

  void setAiPersonality(double value) {
    aiPersonality.value = value;
  }

  void toggleFollowUpAutomation(bool value) =>
      _save(isFollowUpAutomationEnabled, value, {'auto_follow_up': value});
}
