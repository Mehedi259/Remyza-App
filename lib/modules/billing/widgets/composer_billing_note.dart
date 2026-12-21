import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/services/credits_service.dart';
import '../../../data/models/billing_models.dart';
import 'billing_ui.dart';

/// Whether the composer's send button should be disabled. Reading messages
/// is never blocked, and messages aren't charged: running out of leads only
/// stops the AI from answering new people, so it never disables the button
/// (the server still decides and answers 402 if it must).
bool isSendBlocked({bool isDemo = false}) {
  if (!Get.isRegistered<CreditsService>()) return false;
  final credits = Get.find<CreditsService>();
  if (credits.wallet.value == null) return false; // optimistic until loaded
  if (isDemo) return credits.isEmpty;
  return !credits.canSend &&
      credits.blockedReason != BillingCodes.insufficientCredits;
}

/// Out of leads (the composer stays enabled but a notice is shown).
bool _isOutOfLeads(CreditsService credits) {
  final wallet = credits.wallet.value;
  if (wallet == null) return false;
  return wallet.sendingBlockedReason == BillingCodes.insufficientCredits ||
      (credits.isEntitled && wallet.balance == 0);
}

/// One-line hint + CTA above the composer when sending is blocked or the
/// account is out of leads.
class ComposerBillingNote extends StatelessWidget {
  const ComposerBillingNote({super.key, this.isDemo = false});

  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<CreditsService>()) return const SizedBox.shrink();
    final credits = Get.find<CreditsService>();
    return Obx(() {
      if (!isSendBlocked(isDemo: isDemo) &&
          (isDemo || !_isOutOfLeads(credits))) {
        return const SizedBox.shrink();
      }
      final reason = isDemo
          ? BillingCodes.insufficientCredits
          : credits.blockedReason;
      final eta = credits.catalog.value?.numberSetupEtaText;
      final (String text, String? cta, String? route) = switch (reason) {
        BillingCodes.numberNotReady => (
          'Your number is being set up — ${eta == null || eta.isEmpty ? 'usually ready within 1–3 business days' : eta[0].toLowerCase() + eta.substring(1)}.',
          null,
          null,
        ),
        BillingCodes.subscriptionRequired => (
          'Messaging needs Chesera Pro.',
          'See plan',
          AppRoutes.paywall,
        ),
        BillingCodes.setupFeeRequired => (
          'Complete the one-time setup to activate your number.',
          'Activate',
          AppRoutes.myPlan,
        ),
        _ when isDemo => (
          "You've used your free starter leads.",
          'See plan',
          AppRoutes.paywall,
        ),
        _ => (
          "You're out of leads. The AI won't reply to new people until you add more.",
          credits.canBuyPacks ? 'Buy leads' : 'See plan',
          credits.canBuyPacks ? AppRoutes.buyCredits : AppRoutes.paywall,
        ),
      };
      return Container(
        width: double.infinity,
        margin: EdgeInsets.only(bottom: 8.h),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: route == null ? BillingColors.blueSoft : BillingColors.redSoft,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: billingText(
                  12,
                  weight: FontWeight.w600,
                  color: route == null ? BillingColors.blue : BillingColors.red,
                ),
              ),
            ),
            if (cta != null && route != null)
              TextButton(
                onPressed: () => context.push(route),
                child: Text(
                  cta,
                  style: billingText(
                    12,
                    weight: FontWeight.w700,
                    color: BillingColors.blue,
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}
