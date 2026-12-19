import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'billing_ui.dart';

/// Bottom sheet for 402 / 403 billing errors (shown via BillingPrompts).
class OutOfCreditsSheet extends StatelessWidget {
  const OutOfCreditsSheet({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    void close(VoidCallback then) {
      Navigator.of(context).pop();
      then();
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 16.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56.r,
              height: 56.r,
              decoration: const ShapeDecoration(
                color: BillingColors.blueSoft,
                shape: CircleBorder(),
              ),
              child: Icon(icon, color: BillingColors.blue, size: 28.r),
            ),
            SizedBox(height: 16.h),
            Text(
              title,
              textAlign: TextAlign.center,
              style: billingText(
                18,
                weight: FontWeight.w800,
                color: BillingColors.ink,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              message,
              textAlign: TextAlign.center,
              style: billingText(13, height: 1.5),
            ),
            SizedBox(height: 20.h),
            BillingPrimaryButton(
              label: primaryLabel,
              onPressed: () => close(onPrimary),
            ),
            if (secondaryLabel != null) ...[
              SizedBox(height: 8.h),
              BillingPrimaryButton(
                label: secondaryLabel!,
                outlined: true,
                onPressed: () => close(onSecondary ?? () {}),
              ),
            ],
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Not now',
                style: billingText(
                  13,
                  weight: FontWeight.w600,
                  color: BillingColors.subtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
