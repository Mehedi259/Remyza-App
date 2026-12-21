import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../modules/billing/widgets/billing_copy.dart';
import '../../modules/billing/widgets/out_of_credits_sheet.dart';
import '../constants/app_routes.dart';
import '../errors/app_exceptions.dart';
import '../router/app_router.dart';
import '../services/credits_service.dart';
import 'snackbar_helper.dart';

/// Shows billing bottom sheets from controllers (no BuildContext needed).
/// Uses the go_router navigator because the app runs `GetMaterialApp.router`.
class BillingPrompts {
  BillingPrompts._();

  static bool _open = false;

  static BuildContext? get _context =>
      AppRouter.router.routerDelegate.navigatorKey.currentContext;

  /// Handles a send error. Returns true when it was a billing error.
  static bool handleSendError(ApiException e) {
    final credits = Get.isRegistered<CreditsService>()
        ? Get.find<CreditsService>()
        : null;
    if (e.isInsufficientCredits || (e.isPaymentRequired && e.code == null)) {
      outOfCredits();
      credits?.refreshWallet();
      return true;
    }
    // The send endpoints' HasActivePaidSubscription 403 carries no `code`,
    // so a bare 403 for a user without a plan means the same thing.
    final noPlan =
        credits != null &&
        credits.subscription.value != null &&
        !credits.isEntitled;
    if (e.isSubscriptionRequired ||
        (e.isForbidden && e.code == null && noPlan)) {
      subscriptionRequired();
      credits?.refreshWallet();
      return true;
    }
    if (e.code == 'number_not_ready') {
      SnackbarHelper.showError(e.message);
      return true;
    }
    if (e.code == 'number_requires_paid_subscription') {
      SnackbarHelper.showError(BillingCopy.numberAfterTrial);
      return true;
    }
    return false;
  }

  static Future<void> outOfCredits() {
    final credits = Get.isRegistered<CreditsService>()
        ? Get.find<CreditsService>()
        : null;
    final canBuy = credits?.canBuyPacks ?? true;
    return _show(
      OutOfCreditsSheet(
        icon: Icons.bolt_rounded,
        title: "You're out of leads",
        message: BillingCopy.outOfLeadsMessage,
        primaryLabel: canBuy ? 'Buy leads' : 'See plan',
        onPrimary: () => AppRouter.router.push(
          canBuy ? AppRoutes.buyCredits : AppRoutes.paywall,
        ),
      ),
    );
  }

  static Future<void> subscriptionRequired() {
    final credits = Get.isRegistered<CreditsService>()
        ? Get.find<CreditsService>()
        : null;
    final showDemo =
        (credits?.isTrial ?? false) &&
        (credits?.wallet.value?.trial.demoAvailable ?? false);
    final plan = credits?.catalog.value?.plan;
    final monthly = BillingCopy.leads(plan?.monthlyCredits ?? 500);
    return _show(
      OutOfCreditsSheet(
        icon: Icons.workspace_premium_rounded,
        title: 'Messaging needs Chesera Pro',
        message:
            'Get $monthly every month and your own phone number. Incoming messages '
            'and your dashboard keep working.',
        primaryLabel: 'See plan',
        onPrimary: () => AppRouter.router.push(AppRoutes.paywall),
        secondaryLabel: showDemo ? 'Try the demo' : null,
        onSecondary: showDemo
            ? () => AppRouter.router.go(AppRoutes.home)
            : null,
      ),
    );
  }

  static Future<void> _show(Widget sheet) async {
    final context = _context;
    if (context == null || _open) return;
    _open = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        isScrollControlled: true,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => sheet,
      );
    } finally {
      _open = false;
    }
  }
}
