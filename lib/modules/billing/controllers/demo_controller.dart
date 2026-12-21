import 'package:get/get.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_billing_repository.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/billing_models.dart';

/// Trial demo: Chesera texts the user's own phone from a demo number.
class DemoController extends GetxController {
  DemoController({
    IBillingRepository? billing,
    CreditsService? credits,
    SessionService? session,
  }) : _billing = billing ?? Get.find<IBillingRepository>(),
       _credits = credits ?? Get.find<CreditsService>(),
       _session = session ?? Get.find<SessionService>();

  final IBillingRepository _billing;
  final CreditsService _credits;
  final SessionService _session;

  final starting = false.obs;

  /// 403 `demo_unavailable` hides the card for this session.
  final unavailable = false.obs;

  bool get visible =>
      !unavailable.value &&
      _credits.isTrial &&
      (_credits.wallet.value?.trial.demoAvailable ?? false);

  int get balance => _credits.balance;

  /// `+15550100142` → `+1555•••0142`.
  String get maskedPhone {
    final phone = _session.user.value?.phoneNumber ?? '';
    if (phone.length < 8) return 'your phone';
    return '${phone.substring(0, 5)}•••${phone.substring(phone.length - 4)}';
  }

  Future<void> start() async {
    if (starting.value) return;
    starting.value = true;
    try {
      final result = await _billing.startDemo();
      _credits.applyWallet(result.wallet, null);
      if (result.wallet == null) await _credits.refreshWallet();
      SnackbarHelper.showSuccess(
        'Check your phone! Reply like a customer would and watch Chesera answer.',
      );
    } on ApiException catch (e) {
      if (e.code == BillingCodes.businessProfileRequired) {
        SnackbarHelper.showError(e.message);
        AppRouter.router.push(AppRoutes.businessSetup);
      } else if (e.code == BillingCodes.demoUnavailable) {
        unavailable.value = true;
      } else if (e.isPaymentRequired) {
        SnackbarHelper.showError('Your free starter leads are used up.');
        AppRouter.router.push(AppRoutes.paywall);
      } else {
        SnackbarHelper.showError(e.message);
      }
    } finally {
      starting.value = false;
    }
  }
}
