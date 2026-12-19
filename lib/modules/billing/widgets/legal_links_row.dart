import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';

import '../../../data/models/billing_models.dart';
import 'billing_ui.dart';
import 'restore_purchases_button.dart';

/// Terms of Use (EULA) · Privacy Policy · Restore Purchases.
/// Opens the in-app legal pages, which always have content; the public web
/// pages from the catalog are not reliably reachable.
class LegalLinksRow extends StatelessWidget {
  const LegalLinksRow({super.key, required this.legal, required this.isIOS});

  final LegalLinks legal;
  final bool isIOS;

  @override
  Widget build(BuildContext context) {
    Widget link(String label, String route) => TextButton(
      onPressed: () => context.push(route),
      child: Text(
        label,
        style: billingText(
          12,
          weight: FontWeight.w600,
          color: BillingColors.blue,
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2.w,
          children: [
            link('Terms of Use', AppRoutes.termsOfService),
            Text('·', style: billingText(12, color: BillingColors.muted)),
            link('Privacy Policy', AppRoutes.privacyPolicy),
          ],
        ),
        const RestorePurchasesButton(),
      ],
    );
  }
}
