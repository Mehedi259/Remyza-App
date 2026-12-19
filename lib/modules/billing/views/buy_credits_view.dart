import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../controllers/buy_credits_controller.dart';
import '../widgets/billing_ui.dart';
import '../widgets/credit_pack_tile.dart';
import '../widgets/credits_balance_card.dart';
import '../widgets/purchase_progress_overlay.dart';
import '../widgets/restore_purchases_button.dart';

/// Top-up packs (app plan §7.3). Subscribers only (D2).
class BuyCreditsView extends StatefulWidget {
  const BuyCreditsView({super.key});

  @override
  State<BuyCreditsView> createState() => _BuyCreditsViewState();
}

class _BuyCreditsViewState extends State<BuyCreditsView> {
  late final BuyCreditsController controller = Get.find<BuyCreditsController>();

  @override
  void dispose() {
    Get.delete<BuyCreditsController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: billingAppBar(context, 'Buy Credits'),
      body: PurchaseProgressOverlay(
        child: RefreshIndicator(
          onRefresh: () => controller.load(force: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 24.h),
            child: Obx(() {
              final credits = controller.credits;
              final iap = controller.iap;
              if (credits.catalog.value == null &&
                  credits.catalogLoading.value) {
                return const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (!credits.canBuyPacks) return const _UpgradeFirst();

              final packs = controller.packs;
              final busy = iap.state.value.isBusy;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CreditsBalanceCard(showBuyButton: false, compact: true),
                  SizedBox(height: 20.h),
                  Text(
                    'Top up',
                    style: billingText(
                      16,
                      weight: FontWeight.w800,
                      color: BillingColors.ink,
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    'Top-up credits never expire and are used after your monthly credits.',
                    style: billingText(
                      12,
                      color: BillingColors.subtle,
                      height: 1.4,
                    ),
                  ),
                  SizedBox(height: 12.h),
                  if (iap.productsLoading.value && packs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (packs.isEmpty)
                    Text(
                      iap.productsError.value ??
                          "Top-ups aren't available right now. Please try again later.",
                      style: billingText(13, color: BillingColors.red),
                    )
                  else
                    for (final (pack, product) in packs)
                      Padding(
                        padding: EdgeInsets.only(bottom: 12.h),
                        child: CreditPackTile(
                          pack: pack,
                          product: product,
                          enabled: !busy,
                          onBuy: () => controller.buy(pack),
                        ),
                      ),
                  SizedBox(height: 8.h),
                  const Center(child: RestorePurchasesButton()),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _UpgradeFirst extends StatelessWidget {
  const _UpgradeFirst();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 40.h),
    child: Column(
      children: [
        Icon(
          Icons.workspace_premium_rounded,
          size: 48.r,
          color: BillingColors.blue,
        ),
        SizedBox(height: 12.h),
        Text(
          'Top-ups are available with Chesera Pro',
          textAlign: TextAlign.center,
          style: billingText(
            16,
            weight: FontWeight.w800,
            color: BillingColors.ink,
          ),
        ),
        SizedBox(height: 8.h),
        Text(
          'Subscribe to get monthly credits and your own business number, then add more credits any time.',
          textAlign: TextAlign.center,
          style: billingText(13, height: 1.5),
        ),
        SizedBox(height: 20.h),
        BillingPrimaryButton(
          label: 'Upgrade',
          onPressed: () => context.push(AppRoutes.paywall),
        ),
        SizedBox(height: 8.h),
        const RestorePurchasesButton(),
      ],
    ),
  );
}
