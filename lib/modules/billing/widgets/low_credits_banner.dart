import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/services/credits_service.dart';
import '../../../data/models/billing_models.dart';
import 'billing_ui.dart';

/// Home banner: amber when low, red at 0, plus paused follow-ups.
class LowCreditsBanner extends StatelessWidget {
  const LowCreditsBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final credits = Get.find<CreditsService>();
    return Obx(() {
      final wallet = credits.wallet.value;
      if (wallet == null) return const SizedBox.shrink();
      // Trial users without a plan see the DemoCard instead.
      if (credits.isTrial) return const SizedBox.shrink();
      final paused = wallet.pausedFollowups;
      final empty =
          wallet.balance == 0 ||
          wallet.sendingBlockedReason == BillingCodes.insufficientCredits;
      final noPlan =
          wallet.sendingBlockedReason == BillingCodes.subscriptionRequired;
      if (!empty && !wallet.lowBalance && !noPlan && paused == 0) {
        return const SizedBox.shrink();
      }

      final red = empty || noPlan;
      final pct = credits.catalog.value?.lowBalanceThresholdPercent ?? 20;
      final String title;
      if (noPlan) {
        title = 'Messaging needs Chesera Pro.';
      } else if (empty) {
        title =
            "You're out of credits. Sending is paused — incoming messages still arrive.";
      } else if (wallet.lowBalance) {
        title =
            '${formatCredits(wallet.balance)} credits left — below $pct% of your monthly credits.';
      } else {
        title = '';
      }
      final buy = credits.canBuyPacks && !noPlan;
      final fg = red ? BillingColors.red : BillingColors.amber;

      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: red ? BillingColors.redSoft : BillingColors.amberSoft,
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Row(
          children: [
            Icon(
              red ? Icons.error_outline_rounded : Icons.bolt_rounded,
              color: fg,
              size: 20.r,
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.isNotEmpty)
                    Text(
                      title,
                      style: billingText(
                        12,
                        weight: FontWeight.w600,
                        color: fg,
                        height: 1.4,
                      ),
                    ),
                  if (paused > 0)
                    Text(
                      "$paused follow-up${paused == 1 ? '' : 's'} paused — they'll resume when you add credits.",
                      style: billingText(12, color: fg, height: 1.4),
                    ),
                ],
              ),
            ),
            if (red || wallet.lowBalance)
              TextButton(
                onPressed: () => context.push(
                  buy ? AppRoutes.buyCredits : AppRoutes.paywall,
                ),
                child: Text(
                  buy ? 'Top up' : 'See plan',
                  style: billingText(12, weight: FontWeight.w700, color: fg),
                ),
              ),
          ],
        ),
      );
    });
  }
}
