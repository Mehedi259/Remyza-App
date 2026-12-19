import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import '../../../core/services/iap_service.dart';
import 'billing_ui.dart';

/// Wraps a billing screen: blocks taps while a purchase is in progress or
/// being verified, and shows pending / delayed-verification banners.
class PurchaseProgressOverlay extends StatelessWidget {
  const PurchaseProgressOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final iap = Get.find<IapService>();
    return Obx(() {
      final state = iap.state.value;
      final label = switch (state) {
        PurchaseInProgress() => 'Opening the ${iap.storeName}…',
        PurchaseVerifying() => 'Confirming your purchase…',
        PurchaseRestoring() => 'Restoring purchases…',
        _ => null,
      };
      return Stack(
        children: [
          Column(
            children: [
              if (state is PurchasePending)
                _Banner(
                  icon: Icons.hourglass_top_rounded,
                  text:
                      "Waiting for payment approval — we'll add your credits automatically.",
                  onDismiss: iap.resetState,
                ),
              if (state is PurchaseVerifyingDelayed)
                _Banner(
                  icon: Icons.sync_rounded,
                  text: 'Confirming your purchase… this can take a minute.',
                  actionLabel: 'Check again',
                  onAction: iap.retryPending,
                ),
              Expanded(child: child),
            ],
          ),
          if (label != null)
            Positioned.fill(
              child: AbsorbPointer(
                child: Container(
                  color: Colors.white.withValues(alpha: 0.7),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        color: BillingColors.blue,
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        label,
                        style: billingText(
                          14,
                          weight: FontWeight.w600,
                          color: BillingColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 0),
    padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
    decoration: BoxDecoration(
      color: BillingColors.amberSoft,
      borderRadius: BorderRadius.circular(12.r),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18.r, color: BillingColors.amber),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            text,
            style: billingText(12, color: BillingColors.amber, height: 1.4),
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            child: Text(
              actionLabel!,
              style: billingText(
                12,
                weight: FontWeight.w700,
                color: BillingColors.amber,
              ),
            ),
          ),
        if (onDismiss != null)
          IconButton(
            tooltip: 'Dismiss',
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 16.r,
              color: BillingColors.amber,
            ),
          ),
      ],
    ),
  );
}
