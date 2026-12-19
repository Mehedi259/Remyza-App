import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/settings_models.dart';

class NotificationsPrefController extends GetxController {
  final ISettingsRepository _repository = Get.find<ISettingsRepository>();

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
    } on ApiException catch (e) {
      flag.value = previous;
      SnackbarHelper.showError(e.message);
    }
  }

  void togglePush(bool value) =>
      _toggle(isPushEnabled, 'push_notification_enabled', value);

  void toggleEmail(bool value) =>
      _toggle(isEmailEnabled, 'email_alert_enabled', value);

  void toggleSms(bool value) => _toggle(isSmsEnabled, 'sms_alert_enabled', value);

  void toggleLeadAlerts(bool value) =>
      _toggle(isLeadAlertsEnabled, 'instant_lead_alert', value);

  void toggleWeeklyDigest(bool value) =>
      _toggle(isWeeklyDigestEnabled, 'weekly_performance_report', value);
}
