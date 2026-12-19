import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'billing_ui.dart';

/// Check-mark list of plan features (from `catalog.plan.features`).
class PlanFeatureList extends StatelessWidget {
  const PlanFeatureList({super.key, required this.features});

  final List<String> features;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final feature in features)
        Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: Row(
            children: [
              Container(
                width: 20.r,
                height: 20.r,
                decoration: const ShapeDecoration(
                  color: BillingColors.greenSoft,
                  shape: CircleBorder(),
                ),
                child: Icon(
                  Icons.check,
                  color: BillingColors.green,
                  size: 12.r,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(child: Text(feature, style: billingText(13))),
            ],
          ),
        ),
    ],
  );
}
