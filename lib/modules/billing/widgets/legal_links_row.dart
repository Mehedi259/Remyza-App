import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../data/models/billing_models.dart';
import 'billing_ui.dart';
import 'restore_purchases_button.dart';

/// Terms of Use (EULA) · Privacy Policy · Restore Purchases.
/// Links are the PUBLIC catalog URLs (the in-app legal pages need a login).
class LegalLinksRow extends StatelessWidget {
  const LegalLinksRow({super.key, required this.legal, required this.isIOS});

  final LegalLinks legal;
  final bool isIOS;

  @override
  Widget build(BuildContext context) {
    final terms = legal.termsUrl.isNotEmpty
        ? legal.termsUrl
        : (isIOS ? legal.appleStandardEulaUrl : '');
    Widget link(String label, String url) => TextButton(
      onPressed: () => openExternalUrl(url),
      child: Text(
        label,
        style: billingText(
          12,
          weight: FontWeight.w600,
          color: BillingColors.blue,
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2.w,
      children: [
        link('Terms of Use', terms),
        Text('·', style: billingText(12, color: BillingColors.muted)),
        link('Privacy Policy', legal.privacyUrl),
        Text('·', style: billingText(12, color: BillingColors.muted)),
        const RestorePurchasesButton(),
      ],
    );
  }
}
