import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/utils/date_formatter.dart';
import 'billing_ui.dart';

/// Balance + breakdown + next expiry, with links to history and top-ups.
class CreditsBalanceCard extends StatelessWidget {
  const CreditsBalanceCard({
    super.key,
    this.showBuyButton = true,
    this.compact = false,
  });

  final bool showBuyButton;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final credits = Get.find<CreditsService>();
    return Obx(() {
      final wallet = credits.wallet.value;
      if (wallet == null) return const SizedBox.shrink();
      final b = wallet.breakdown;
      final parts = <(String, int)>[
        ('Monthly', b.currentMonth),
        ('Rolled over', b.rollover),
        ('Starter', b.trial),
        ('Bonus', b.bonus),
        ('Top-ups', b.purchased),
      ].where((e) => e.$2 > 0).toList();
      final expiry = wallet.nextExpiry;
      final balanceColor = wallet.balance == 0
          ? BillingColors.red
          : wallet.lowBalance
          ? BillingColors.amber
          : BillingColors.ink;

      return BillingCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Credits',
                    style: billingText(
                      14,
                      weight: FontWeight.w700,
                      color: BillingColors.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push(AppRoutes.creditHistory),
                  child: Text(
                    'History',
                    style: billingText(
                      12,
                      weight: FontWeight.w600,
                      color: BillingColors.blue,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              formatCredits(wallet.balance),
              style: billingText(
                compact ? 26 : 32,
                weight: FontWeight.w900,
                color: balanceColor,
                height: 1.1,
              ),
            ),
            Text(
              'credits available',
              style: billingText(12, color: BillingColors.muted),
            ),
            if (!compact && parts.isNotEmpty) ...[
              SizedBox(height: 12.h),
              Wrap(
                spacing: 8.w,
                runSpacing: 6.h,
                children: [
                  for (final (label, value) in parts)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 4.h,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Text(
                        '$label ${formatCredits(value)}',
                        style: billingText(11, weight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ],
            if (expiry != null &&
                expiry.credits > 0 &&
                expiry.expiresAt != null) ...[
              SizedBox(height: 10.h),
              Text(
                '${formatCredits(expiry.credits)} credits expire on ${DateFormatter.shortDate(expiry.expiresAt)}',
                style: billingText(12, color: BillingColors.subtle),
              ),
            ],
            if (wallet.lowBalance && wallet.balance > 0) ...[
              SizedBox(height: 6.h),
              Text(
                'Running low — top up so sending never pauses.',
                style: billingText(
                  12,
                  color: BillingColors.amber,
                  weight: FontWeight.w600,
                ),
              ),
            ],
            if (showBuyButton && credits.canBuyPacks) ...[
              SizedBox(height: 12.h),
              BillingPrimaryButton(
                label: 'Buy credits',
                outlined: true,
                onPressed: () => context.push(AppRoutes.buyCredits),
              ),
            ],
          ],
        ),
      );
    });
  }
}
