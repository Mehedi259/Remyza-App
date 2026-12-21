import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../controllers/demo_controller.dart';
import 'billing_ui.dart';

/// Shown to starter users (free starter leads, no plan yet).
class DemoCard extends StatelessWidget {
  const DemoCard({super.key});

  @override
  Widget build(BuildContext context) {
    final demo = Get.isRegistered<DemoController>()
        ? Get.find<DemoController>()
        : Get.put(DemoController());
    return Obx(() {
      if (!demo.visible) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(bottom: 12.h),
        child: BillingCard(
          borderColor: BillingColors.blue,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                demo.balance == 1
                    ? 'You have 1 free starter lead.'
                    : 'You have ${formatCredits(demo.balance)} free starter leads.',
                style: billingText(
                  15,
                  weight: FontWeight.w800,
                  color: BillingColors.ink,
                ),
              ),
              SizedBox(height: 6.h),
              Text(
                "See Chesera in action: we'll text your phone (${demo.maskedPhone}) from our demo "
                'number. Reply like a customer would and watch Chesera answer and capture the lead.',
                style: billingText(12, height: 1.5),
              ),
              SizedBox(height: 12.h),
              BillingPrimaryButton(
                label: 'Start demo',
                loading: demo.starting.value,
                onPressed: demo.start,
              ),
              SizedBox(height: 4.h),
              Center(
                child: TextButton(
                  onPressed: () => context.push(AppRoutes.paywall),
                  child: Text(
                    'Get my own number →',
                    style: billingText(
                      13,
                      weight: FontWeight.w700,
                      color: BillingColors.blue,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
