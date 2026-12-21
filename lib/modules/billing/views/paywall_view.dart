import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/services/iap_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../data/models/billing_models.dart';
import '../controllers/paywall_controller.dart';
import '../widgets/billing_copy.dart';
import '../widgets/billing_ui.dart';
import '../widgets/credits_balance_card.dart';
import '../widgets/lead_definition_card.dart';
import '../widgets/legal_links_row.dart';
import '../widgets/plan_feature_list.dart';
import '../widgets/purchase_progress_overlay.dart';
import '../widgets/subscription_disclosure.dart';

/// Chesera Pro paywall (app plan §7.1). Prices always come from the store.
class PaywallView extends StatefulWidget {
  const PaywallView({super.key});

  @override
  State<PaywallView> createState() => _PaywallViewState();
}

class _PaywallViewState extends State<PaywallView> {
  late final PaywallController controller = Get.find<PaywallController>();

  @override
  void dispose() {
    Get.delete<PaywallController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: billingAppBar(context, 'Chesera Pro', close: true),
      body: PurchaseProgressOverlay(
        child: Obx(() {
          final catalog = controller.catalog;
          if (catalog == null) {
            if (controller.error != null && !controller.loading) {
              return _ErrorState(
                message: controller.error!,
                onRetry: controller.retry,
              );
            }
            return const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: controller.retry,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 24.h),
              child: controller.isEntitled
                  ? _Subscribed(controller: controller, catalog: catalog)
                  : _Offer(controller: controller, catalog: catalog),
            ),
          );
        }),
      ),
    );
  }
}

class _Offer extends StatelessWidget {
  const _Offer({required this.controller, required this.catalog});

  final PaywallController controller;
  final BillingCatalog catalog;

  @override
  Widget build(BuildContext context) => Obx(() => _build(context));

  Widget _build(BuildContext context) {
    final plan = catalog.plan;
    final price = controller.price;
    final setupPrice = controller.setupFeePrice;
    final isIOS = controller.iap.isIOS;
    final features = BillingCopy.planFeatures(plan);
    final hasTrial = BillingCopy.hasTrial(catalog);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                plan.name,
                style: billingText(
                  28,
                  weight: FontWeight.w900,
                  color: BillingColors.ink,
                  height: 1.2,
                ),
              ),
            ),
            if (plan.marketingBadge.visible && !plan.setupFeeOn)
              BillingBadge(plan.marketingBadge.text),
          ],
        ),
        SizedBox(height: 6.h),
        if (price != null)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: price,
                  style: billingText(
                    24,
                    weight: FontWeight.w800,
                    color: BillingColors.blue,
                  ),
                ),
                TextSpan(
                  text: ' / month',
                  style: billingText(14, color: BillingColors.subtle),
                ),
              ],
            ),
          )
        else if (controller.iap.productsLoading.value)
          SizedBox(
            height: 28.h,
            child: const Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else
          Text(
            controller.error ?? 'This plan is not available right now.',
            style: billingText(13, color: BillingColors.red),
          ),
        if (plan.description.isNotEmpty) ...[
          SizedBox(height: 8.h),
          Text(plan.description, style: billingText(13, height: 1.5)),
        ],
        SizedBox(height: 20.h),
        PlanFeatureList(features: features),
        SizedBox(height: 4.h),
        LeadDefinitionCard(catalog: catalog),
        if (hasTrial) _TrialLine(BillingCopy.trialLine(catalog)),
        _Note(BillingCopy.resetLine(catalog)),
        _Note(BillingCopy.extraLeadsLine(plan.monthlyCredits)),
        if (!hasTrial) _Note(BillingCopy.etaLine(catalog)),
        SizedBox(height: 20.h),
        if (controller.managedElsewhere)
          _Info(
            PurchaseManagedElsewhere(
              controller.subscription!.storeName,
            ).message,
          )
        else ...[
          BillingPrimaryButton(
            label: BillingCopy.subscribeLabel(catalog, price),
            onPressed: price == null ? null : controller.subscribe,
          ),
          if (hasTrial && price != null) ...[
            SizedBox(height: 8.h),
            Center(
              child: Text(
                'Then $price/month. Cancel anytime.',
                textAlign: TextAlign.center,
                style: billingText(
                  12,
                  weight: FontWeight.w600,
                  color: BillingColors.body,
                ),
              ),
            ),
          ],
          if (setupPrice != null) ...[
            SizedBox(height: 8.h),
            Center(
              child: Text(
                '+ one-time setup $setupPrice to activate your number',
                textAlign: TextAlign.center,
                style: billingText(
                  12,
                  weight: FontWeight.w600,
                  color: BillingColors.body,
                ),
              ),
            ),
          ],
        ],
        SizedBox(height: 16.h),
        if (price != null)
          SubscriptionDisclosure(catalog: catalog, price: price, isIOS: isIOS),
        SizedBox(height: 8.h),
        LegalLinksRow(legal: catalog.legal, isIOS: isIOS),
      ],
    );
  }
}

class _Subscribed extends StatelessWidget {
  const _Subscribed({required this.controller, required this.catalog});

  final PaywallController controller;
  final BillingCatalog catalog;

  @override
  Widget build(BuildContext context) => Obx(() => _build(context));

  Widget _build(BuildContext context) {
    final sub = controller.subscription ?? SubscriptionStatusModel.none;
    final end = DateFormatter.shortDate(sub.currentPeriodEnd);
    final trialEnd = DateFormatter.shortDate(
      controller.credits.freeTrialEndsAt ?? sub.currentPeriodEnd,
    );
    final inTrial = controller.credits.inFreeTrial;
    final status = sub.hasPaymentProblem
        ? 'Payment problem'
        : inTrial
        ? (sub.isCanceling
              ? 'Free trial — ends $trialEnd (auto-renew is off)'
              : 'Free trial — ends $trialEnd')
        : sub.isCanceling
        ? 'Cancels on $end'
        : sub.currentPeriodEnd != null
        ? 'Renews on $end'
        : 'Active';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sub.hasPaymentProblem) ...[
          _Info(
            "There's a problem with your payment. Update it in ${sub.storeName} to keep your plan.",
            warning: true,
          ),
          SizedBox(height: 12.h),
        ],
        BillingCard(
          borderColor: BillingColors.blue,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      catalog.plan.name,
                      style: billingText(
                        24,
                        weight: FontWeight.w900,
                        color: BillingColors.ink,
                      ),
                    ),
                  ),
                  BillingBadge(inTrial ? 'Free trial' : 'Active'),
                ],
              ),
              if (controller.price != null) ...[
                SizedBox(height: 4.h),
                Text(
                  '${controller.price} / month',
                  style: billingText(
                    16,
                    weight: FontWeight.w700,
                    color: BillingColors.blue,
                  ),
                ),
              ],
              SizedBox(height: 8.h),
              Text(status, style: billingText(12, color: BillingColors.subtle)),
              if (inTrial) ...[
                SizedBox(height: 6.h),
                Text(
                  BillingCopy.numberAfterTrial,
                  style: billingText(
                    12,
                    color: BillingColors.blue,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: 16.h),
        const CreditsBalanceCard(showBuyButton: false),
        SizedBox(height: 16.h),
        if (controller.managedElsewhere) ...[
          _Info(PurchaseManagedElsewhere(sub.storeName).message),
          SizedBox(height: 12.h),
        ],
        BillingPrimaryButton(
          label: 'Buy more leads',
          onPressed: () => context.push(AppRoutes.buyCredits),
        ),
        SizedBox(height: 10.h),
        BillingPrimaryButton(
          label: 'Manage subscription',
          outlined: true,
          onPressed: controller.manage,
        ),
        SizedBox(height: 8.h),
        LegalLinksRow(legal: catalog.legal, isIOS: controller.iap.isIOS),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 6.h),
    child: Text(
      text,
      style: billingText(12, color: BillingColors.subtle, height: 1.4),
    ),
  );
}

class _TrialLine extends StatelessWidget {
  const _TrialLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.only(top: 4.h, bottom: 2.h),
    padding: EdgeInsets.all(12.w),
    decoration: BoxDecoration(
      color: BillingColors.greenSoft,
      borderRadius: BorderRadius.circular(12.r),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.card_giftcard_rounded,
          size: 18.r,
          color: BillingColors.green,
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Text(
            text,
            style: billingText(
              12,
              weight: FontWeight.w600,
              color: BillingColors.ink,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.text, {this.warning = false});

  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(12.w),
    decoration: BoxDecoration(
      color: warning ? BillingColors.amberSoft : BillingColors.blueSoft,
      borderRadius: BorderRadius.circular(12.r),
    ),
    child: Text(
      text,
      style: billingText(
        12,
        color: warning ? BillingColors.amber : BillingColors.blue,
        height: 1.5,
      ),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(32.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, size: 40.r, color: BillingColors.muted),
          SizedBox(height: 12.h),
          Text(
            message,
            textAlign: TextAlign.center,
            style: billingText(14, height: 1.5),
          ),
          SizedBox(height: 16.h),
          SizedBox(
            width: 160.w,
            child: BillingPrimaryButton(label: 'Try again', onPressed: onRetry),
          ),
        ],
      ),
    ),
  );
}
