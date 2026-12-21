import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../data/models/billing_models.dart';
import 'billing_copy.dart';
import 'billing_ui.dart';

/// "What counts as a lead" card, from `catalog.lead_definition`.
class LeadDefinitionCard extends StatelessWidget {
  const LeadDefinitionCard({super.key, required this.catalog});

  final BillingCatalog catalog;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.symmetric(vertical: 8.h),
    padding: EdgeInsets.all(12.w),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(12.r),
      border: Border.all(color: BillingColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.person_outline_rounded,
          size: 18.r,
          color: BillingColors.blue,
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What counts as a lead',
                style: billingText(
                  13,
                  weight: FontWeight.w700,
                  color: BillingColors.ink,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                BillingCopy.leadDefinition(catalog),
                style: billingText(12, height: 1.5),
              ),
              SizedBox(height: 4.h),
              Text(
                "You're not charged per message.",
                style: billingText(12, color: BillingColors.subtle),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
