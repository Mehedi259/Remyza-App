import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../data/models/billing_models.dart';
import 'billing_ui.dart';

/// One top-up pack: credits, store price, badge and price per credit.
class CreditPackTile extends StatelessWidget {
  const CreditPackTile({
    super.key,
    required this.pack,
    required this.product,
    required this.onBuy,
    this.enabled = true,
  });

  final StoreProductRef pack;
  final ProductDetails product;
  final VoidCallback onBuy;
  final bool enabled;

  String? get perCredit {
    final credits = pack.credits ?? 0;
    if (credits <= 0 || product.rawPrice <= 0) return null;
    final each = product.rawPrice / credits;
    final symbol = product.currencySymbol.isNotEmpty
        ? product.currencySymbol
        : '${product.currencyCode} ';
    return '$symbol${each.toStringAsFixed(each < 0.1 ? 3 : 2)} per credit';
  }

  @override
  Widget build(BuildContext context) {
    final badge = pack.badge;
    return Semantics(
      button: true,
      label: '${pack.credits ?? 0} credits for ${product.price}',
      child: InkWell(
        borderRadius: BorderRadius.circular(16.r),
        onTap: enabled ? onBuy : null,
        child: Container(
          padding: EdgeInsets.all(16.w),
          decoration: billingCardDecoration(
            borderColor: badge != null
                ? BillingColors.blue
                : BillingColors.border,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${formatCredits(pack.credits ?? 0)} credits',
                            style: billingText(
                              16,
                              weight: FontWeight.w800,
                              color: BillingColors.ink,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          SizedBox(width: 8.w),
                          BillingBadge(
                            badge,
                            color: BillingColors.blue,
                            background: BillingColors.blueSoft,
                          ),
                        ],
                      ],
                    ),
                    if (perCredit != null) ...[
                      SizedBox(height: 4.h),
                      Text(
                        perCredit!,
                        style: billingText(12, color: BillingColors.muted),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              FilledButton(
                onPressed: enabled ? onBuy : null,
                style: FilledButton.styleFrom(
                  backgroundColor: BillingColors.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
                child: Text(
                  product.price,
                  style: billingText(
                    14,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
