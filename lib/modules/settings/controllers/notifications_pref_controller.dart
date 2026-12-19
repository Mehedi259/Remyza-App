import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/settings_models.dart';
import 'settings_controller.dart';

class NotificationsPrefController extends GetxController {
  final ISettingsRepository _repository = Get.find<ISettingsRepository>();

  /// The account-wide switch (`all_notification`), same as on Settings.
  final isAllEnabled = true.obs;
  final isPushEnabled = true.obs;
  final isEmailEnabled = true.obs;
  final isSmsEnabled = false.obs;
  final isLeadAlertsEnabled = true.obs;
  final isWeeklyDigestEnabled = true.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    try {
      _apply(await _repository.getNotificationSettings());
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  void _apply(NotificationSettingsModel s) {
    isAllEnabled.value = s.allNotification;
    isPushEnabled.value = s.push;
    isEmailEnabled.value = s.email;
    isSmsEnabled.value = s.sms;
    isLeadAlertsEnabled.value = s.instantLeadAlert;
    isWeeklyDigestEnabled.value = s.weeklyPerformanceReport;
  }

  Future<void> _toggle(RxBool flag, String field, bool value) async {
    final previous = flag.value;
    flag.value = value;
    try {
      _apply(await _repository.toggleNotification(field, value));
      _syncSettingsSwitch();
    } on ApiException catch (e) {
      flag.value = previous;
      SnackbarHelper.showError(e.message);
    }
  }

  void togglePush(bool value) =>
      _toggle(isPushEnabled, 'push_notification_enabled', value);

  void toggleEmail(bool value) =>
      _toggle(isEmailEnabled, 'email_alert_enabled', value);

  void toggleSms(bool value) =>
      _toggle(isSmsEnabled, 'sms_alert_enabled', value);

  void toggleLeadAlerts(bool value) =>
      _toggle(isLeadAlertsEnabled, 'instant_lead_alert', value);

  void toggleWeeklyDigest(bool value) =>
      _toggle(isWeeklyDigestEnabled, 'weekly_performance_report', value);

  /// Turns every notification on or off in one request; the server sets
  /// each channel to match.
  Future<void> toggleAll(bool value) async {
    final previous = isAllEnabled.value;
    isAllEnabled.value = value;
    try {
      _apply(await _repository.setAllNotifications(value));
      _syncSettingsSwitch();
    } on ApiException catch (e) {
      isAllEnabled.value = previous;
      SnackbarHelper.showError(e.message);
    }
  }

  /// Keeps the switch on the Settings screen in step with the server.
  void _syncSettingsSwitch() {
    if (Get.isRegistered<SettingsController>()) {
      Get.find<SettingsController>().isNotificationsEnabled.value =
          isAllEnabled.value;
    }
  }
}
