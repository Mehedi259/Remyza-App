import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import 'billing_ui.dart';

/// One-time setup fee at number activation (only when the fee is ON and
/// unpaid). If the store product isn't loaded the step is skipped; the
/// backend doesn't block in that case.
class SetupFeeStep extends StatefulWidget {
  const SetupFeeStep({super.key});

  @override
  State<SetupFeeStep> createState() => _SetupFeeStepState();
}

class _SetupFeeStepState extends State<SetupFeeStep> {
  final credits = Get.find<CreditsService>();
  final iap = Get.find<IapService>();

  @override
  void initState() {
    super.initState();
    if (credits.setupFeeDue) iap.loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final product = credits.catalog.value?.plan.setupFee.product;
      if (!credits.setupFeeDue || product == null) {
        return const SizedBox.shrink();
      }
      final price = iap.priceFor(product);
      if (price == null) return const SizedBox.shrink();
      final busy = iap.state.value.isBusy;
      return BillingCard(
        borderColor: BillingColors.blue,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'One-time setup — $price',
              style: billingText(
                15,
                weight: FontWeight.w800,
                color: BillingColors.ink,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              'Activates and registers your dedicated business number.',
              style: billingText(12, height: 1.5),
            ),
            SizedBox(height: 12.h),
            BillingPrimaryButton(
              label: 'Pay setup fee',
              loading: busy,
              onPressed: iap.buySetupFee,
            ),
          ],
        ),
      );
    });
  }
}
