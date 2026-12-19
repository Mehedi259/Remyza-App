import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/services/iap_service.dart';
import 'billing_ui.dart';

/// Restore Purchases (required on the paywall, the store screen and Settings).
class RestorePurchasesButton extends StatelessWidget {
  const RestorePurchasesButton({super.key});

  @override
  Widget build(BuildContext context) {
    final iap = Get.find<IapService>();
    return Obx(() {
      final restoring = iap.state.value is PurchaseRestoring;
      return TextButton(
        onPressed: restoring || iap.state.value.isBusy ? null : iap.restore,
        child: Text(
          restoring ? 'Restoring…' : 'Restore Purchases',
          style: billingText(
            12,
            weight: FontWeight.w600,
            color: BillingColors.blue,
          ),
        ),
      );
    });
  }
}
