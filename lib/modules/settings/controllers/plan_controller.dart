import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_business_repository.dart';
import '../../../core/interfaces/i_leads_repository.dart';
import '../../../core/interfaces/i_billing_repository.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../billing/widgets/billing_copy.dart';
import '../../../data/models/billing_models.dart';
import '../../../data/models/business_models.dart';
import '../../../data/models/settings_models.dart';

/// Next messaging-activation step offered on the My Plan screen.
enum ActivationAction {
  none,
  subscribe,
  editBusiness,
  paySetupFee,

  /// Free trial: the number is set up after the first payment.
  waitForTrialEnd,
  createProfile,
  completeProfile,
  createCampaign,
}

class PlanController extends GetxController {
  final ISettingsRepository _settings = Get.find<ISettingsRepository>();
  final IBusinessRepository _business = Get.find<IBusinessRepository>();
  final IBillingRepository _billing = Get.find<IBillingRepository>();
  final CreditsService credits = Get.find<CreditsService>();
  final IapService iap = Get.find<IapService>();

  /// `GET billing/usage/?period=current`
  final Rxn<UsageSummaryModel> usage = Rxn<UsageSummaryModel>();

  final Rxn<PlanProgressModel> plan = Rxn<PlanProgressModel>();
  final Rxn<LeadStats> leadStats = Rxn<LeadStats>();
  final RxBool isLoading = false.obs;

  /// Name of the activation call in flight, or empty.
  final RxString busyAction = ''.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    try {
      isLoading.value = plan.value == null;
      plan.value = await _settings.getPlanAndProgress();
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isLoading.value = false;
    }
    try {
      leadStats.value = await Get.find<ILeadsRepository>().getStats();
    } catch (e) {
      Get.log('Error loading lead stats: $e');
    }
    await Future.wait([credits.refreshAll(), _loadUsage()]);
    // Store price for the plan card (no-op once loaded).
    await iap.loadProducts();
  }

  Future<void> _loadUsage() async {
    try {
      usage.value = await _billing.getUsage(period: 'current');
    } catch (e) {
      Get.log('Error loading usage: $e');
    }
  }

  ActivationAction get nextAction {
    final status = plan.value?.activationStatus;
    final noPlan =
        status == 'subscription_required' ||
        (credits.subscription.value != null && !credits.isEntitled);
    if (noPlan) return ActivationAction.subscribe;
    switch (status) {
      case 'business_profile_required':
      case 'compliance_required':
        return ActivationAction.editBusiness;
      case 'sender_profile_required':
        // No number during the free trial; it's set up after the first
        // payment (the backend answers 403 otherwise).
        if (credits.inFreeTrial) return ActivationAction.waitForTrialEnd;
        // The one-time setup fee gates number activation (D3).
        return credits.setupFeeDue
            ? ActivationAction.paySetupFee
            : ActivationAction.createProfile;
      case 'needs_attention':
        return ActivationAction.completeProfile;
      case 'campaign_required':
        return ActivationAction.createCampaign;
      default:
        return ActivationAction.none;
    }
  }

  bool get canSync => plan.value?.hasSenderProfile ?? false;

  Future<void> createSenderProfile() =>
      _run('profile', _business.createSenderProfile);

  Future<void> completeSenderProfile() =>
      _run('complete', _business.completeSenderProfile);

  Future<void> createCampaign() => _run('campaign', _business.createCampaign);

  Future<void> syncStatus() => _run('sync', _business.syncSenderProfile);

  Future<void> _run(
    String name,
    Future<SentDmActionResult> Function() call,
  ) async {
    if (busyAction.value.isNotEmpty) return;
    try {
      busyAction.value = name;
      final result = await call();
      if (result.message.isNotEmpty) SnackbarHelper.showSuccess(result.message);
    } on ApiException catch (e) {
      // 403 number_requires_paid_subscription: still in the free trial.
      final trialGate = e.code == BillingCodes.numberRequiresPaidSubscription;
      SnackbarHelper.showError(
        trialGate ? BillingCopy.numberAfterTrial : e.message,
      );
      // 403 setup_fee_required / subscription_required: refresh so the
      // setup-fee step or the Subscribe action shows up.
      if (trialGate || e.isSetupFeeRequired || e.isSubscriptionRequired) {
        await credits.refreshAll();
      }
    } finally {
      busyAction.value = '';
    }
    await load();
  }
}
