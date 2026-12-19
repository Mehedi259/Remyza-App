import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../data/models/billing_models.dart';
import 'billing_copy.dart';
import 'billing_ui.dart';

/// "What uses credits" (expandable), from `catalog.credit_costs`.
class CreditCostTable extends StatelessWidget {
  const CreditCostTable({
    super.key,
    required this.costs,
    this.initiallyExpanded = false,
  });

  final CreditCosts costs;
  final bool initiallyExpanded;

  static String _cost(int n) =>
      n == 0 ? 'free' : BillingCopy.plural(n, 'credit');

  List<(String, String)> get rows => [
    (
      'SMS sent',
      '${_cost(costs.smsOutboundPerSegment)} per 160-character segment (70 with emoji)',
    ),
    ('SMS received', _cost(costs.smsInboundPerMessage)),
    (
      'MMS',
      '${_cost(costs.mmsOutbound)} sent · ${_cost(costs.mmsInbound)} received',
    ),
    (
      'WhatsApp',
      '${_cost(costs.whatsappOutboundConversation)} per ${costs.whatsappWindowHours}-hour conversation',
    ),
    (
      'Email',
      costs.emailOutbound == 0 && costs.emailInbound == 0
          ? 'free'
          : _cost(costs.emailOutbound),
    ),
  ];

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      initiallyExpanded: initiallyExpanded,
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.only(bottom: 8.h),
      title: Text(
        'What uses credits',
        style: billingText(
          14,
          weight: FontWeight.w700,
          color: BillingColors.ink,
        ),
      ),
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 4.h),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110.w,
                  child: Text(
                    label,
                    style: billingText(12, weight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: billingText(12, color: BillingColors.subtle),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
