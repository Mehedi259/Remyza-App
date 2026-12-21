import 'dart:convert';
import 'dart:typed_data';

import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_business_repository.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../billing/widgets/billing_copy.dart';
import '../../../data/models/settings_models.dart';

class SmsNumberController extends GetxController {
  final ISettingsRepository _settings = Get.find<ISettingsRepository>();

  final Rxn<CheseraNumberModel> number = Rxn<CheseraNumberModel>();
  final RxBool isLoading = false.obs;

  String get displayNumber => number.value?.phoneNumber ?? 'Not assigned yet';
  bool get isAssigned => number.value?.phoneNumber != null;
  bool get isActive => number.value?.smsRcsActive ?? false;

  String get statusMessage {
    if (needsPlan) {
      return 'Subscribe to Chesera Pro to get your own phone number.';
    }
    if (waitingForTrialEnd) return BillingCopy.numberAfterTrial;
    final message = number.value?.message ?? '';
    return isActive || message.isEmpty
        ? 'This is your dedicated Chesera SMS number. Share it to automatically capture leads.'
        : message;
  }

  /// Without Chesera Pro no number is being set up, so do not say "pending".
  bool get needsPlan {
    if (isAssigned || !Get.isRegistered<CreditsService>()) return false;
    final sub = Get.find<CreditsService>().subscription.value;
    return sub != null && !sub.isEntitled;
  }

  /// In the free trial with no number yet: it's set up after the first
  /// payment, so nothing can be activated now.
  bool get waitingForTrialEnd {
    if (isAssigned || !Get.isRegistered<CreditsService>()) return false;
    return Get.find<CreditsService>().inFreeTrial;
  }

  String get statusLabel {
    if (isActive) return 'Active';
    if (needsPlan) return 'Not active';
    if (waitingForTrialEnd) return 'After free trial';
    switch (number.value?.status) {
      case 'assigned':
        return 'Assigned';
      case 'needs_attention':
        return 'Needs attention';
      default:
        return 'Pending';
    }
  }

  Uint8List? get qrBytes {
    final data = number.value?.qrCodeBase64;
    if (data == null) return null;
    try {
      return base64Decode(data.split(',').last);
    } catch (_) {
      return null;
    }
  }

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    try {
      isLoading.value = number.value == null;
      number.value = await _settings.getCheseraNumber();
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isLoading.value = false;
    }
    if (Get.isRegistered<CreditsService>()) {
      await Get.find<CreditsService>().refreshAll();
    }
  }

  /// Pulls the latest Sender Profile status from Sent.dm, then reloads.
  /// Sync needs a paid subscription; without one the plain reload still runs.
  Future<void> refreshNumber() async {
    try {
      await Get.find<IBusinessRepository>().syncSenderProfile();
    } on ApiException catch (e) {
      // 403 setup_fee_required / subscription_required /
      // number_requires_paid_subscription are shown by the billing section
      // (refreshed in load()).
      if (!e.isForbidden && !e.isNotFound) SnackbarHelper.showError(e.message);
    }
    await load();
  }
}
