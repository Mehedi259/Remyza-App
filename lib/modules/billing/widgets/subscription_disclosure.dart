import 'package:flutter/material.dart';

import '../../../data/models/billing_models.dart';
import 'billing_copy.dart';
import 'billing_ui.dart';

/// Auto-renew terms shown under the Subscribe button.
class SubscriptionDisclosure extends StatelessWidget {
  const SubscriptionDisclosure({
    super.key,
    required this.catalog,
    required this.price,
    required this.isIOS,
  });

  final BillingCatalog catalog;
  final String price;
  final bool isIOS;

  @override
  Widget build(BuildContext context) => Text(
    BillingCopy.disclosure(catalog: catalog, price: price, isIOS: isIOS),
    style: billingText(11, color: BillingColors.subtle, height: 1.5),
  );
}
