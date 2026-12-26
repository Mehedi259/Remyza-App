import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/billing_models.dart';
import '../../../../data/models/settings_models.dart';
import '../../billing/widgets/billing_copy.dart';
import '../../billing/widgets/billing_ui.dart';
import '../../billing/widgets/credits_balance_card.dart';
import '../../billing/widgets/demo_card.dart';
import '../../billing/widgets/restore_purchases_button.dart';
import '../../billing/widgets/setup_fee_step.dart';
import '../controllers/plan_controller.dart';

class MyPlanView extends StatelessWidget {
  const MyPlanView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(PlanController());
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: EdgeInsets.only(left: 16.w),
          child: Center(
            child: GestureDetector(
              onTap: () => context.pop(),
              child: Container(
                width: 32.r,
                height: 32.r,
                decoration: ShapeDecoration(
                  color: Colors.black.withValues(alpha: 0.05),
                  shape: const CircleBorder(),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 14.r,
                  color: const Color(0xFF021649),
                ),
              ),
            ),
          ),
        ),
        title: Text(
          'My Plan',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18.sp,
            fontFamily: 'Nunito Sans',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }
        final plan = controller.plan.value ?? const PlanProgressModel();
        return RefreshIndicator(
          onRefresh: controller.load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildActivePlanCard(context, controller, plan),
                SizedBox(height: 16.h),
                const DemoCard(),
                const CreditsBalanceCard(),
                SizedBox(height: 16.h),
                const SetupFeeStep(),
                _buildActivationCard(context, controller, plan),
                SizedBox(height: 16.h),
                _buildUsageCard(
                  controller.usage.value,
                  controller.leadStats.value?.total ?? 0,
                ),
                SizedBox(height: 16.h),
                _buildFeaturesCard(
                  controller.credits.catalog.value == null
                      ? const []
                      : BillingCopy.planFeatures(
                          controller.credits.catalog.value!.plan,
                        ),
                ),
                SizedBox(height: 32.h),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildActivePlanCard(
    BuildContext context,
    PlanController controller,
    PlanProgressModel plan,
  ) {
    final credits = controller.credits;
    final sub = credits.subscription.value;
    final catalog = credits.catalog.value;
    // Billing subscription is the source of truth; plan-and-progress is the
    // fallback for backends without billing.
    final active = sub?.isEntitled ?? plan.hasActiveSubscription;
    final name = active
        ? (catalog?.plan.name ?? 'Chesera Pro')
        : (credits.isTrial ? 'Starter' : 'Free');
    // Store-localized price (never the old record's `amount`), only for a plan
    // the user has: under "Free" it would read as the price of the free plan.
    final price = !active || catalog == null
        ? null
        : controller.iap.priceFor(catalog.plan.product);
    final end = DateFormatter.shortDate(
      sub?.currentPeriodEnd ?? plan.expiresAt,
    );
    final inTrial = active && credits.inFreeTrial;
    final String renewal;
    if (!active) {
      renewal =
          'Subscribe to Chesera Pro to get your own phone number and leads every month.';
    } else if (sub?.hasPaymentProblem ?? false) {
      renewal =
          "Payment problem — update it in ${sub!.storeName} to keep your plan.";
    } else if (inTrial) {
      final trialEnd = DateFormatter.shortDate(
        credits.freeTrialEndsAt ?? sub?.currentPeriodEnd,
      );
      renewal = (sub?.isCanceling ?? false)
          ? 'Free trial — ends $trialEnd (auto-renew is off)'
          : 'Free trial — ends $trialEnd';
    } else if (sub?.isCanceling ?? false) {
      renewal = 'Cancels on $end';
    } else if ((sub?.currentPeriodEnd ?? plan.expiresAt) == null) {
      renewal = 'Active';
    } else {
      renewal = 'Renews on $end';
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.w),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: BorderSide(width: 2.w, color: const Color(0xFF2563EB)),
          borderRadius: BorderRadius.circular(20.r),
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x11000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: const Color(0xFF0F172A),
                  fontSize: 28.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                ),
              ),
              if (price != null) ...[
                SizedBox(height: 8.h),
                Text(
                  price,
                  style: TextStyle(
                    color: const Color(0xFF2563EB),
                    fontSize: 22.sp,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ],
              SizedBox(height: 12.h),
              Text(
                renewal,
                style: TextStyle(
                  color: (sub?.hasPaymentProblem ?? false)
                      ? const Color(0xFFB45309)
                      : const Color(0xFF94A3B8),
                  fontSize: 12.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                ),
              ),
              if (inTrial) ...[
                SizedBox(height: 6.h),
                Text(
                  BillingCopy.numberAfterTrial,
                  style: TextStyle(
                    color: const Color(0xFF2563EB),
                    fontSize: 12.sp,
                    fontFamily: 'Inter',
                    height: 1.4,
                  ),
                ),
              ],
              SizedBox(height: 14.h),
              if (!active)
                BillingPrimaryButton(
                  label: 'Upgrade',
                  onPressed: () => context.push(AppRoutes.paywall),
                )
              else ...[
                BillingPrimaryButton(
                  label: 'Buy more leads',
                  onPressed: () => context.push(AppRoutes.buyCredits),
                ),
                SizedBox(height: 8.h),
                BillingPrimaryButton(
                  label: 'Manage subscription',
                  outlined: true,
                  onPressed: controller.iap.openManageSubscription,
                ),
              ],
              const Center(child: RestorePurchasesButton()),
            ],
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
              decoration: ShapeDecoration(
                color: active
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFF1F5F9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
              child: Text(
                inTrial
                    ? 'Free trial'
                    : active
                    ? 'Active'
                    : (credits.isTrial ? 'Starter' : 'Free'),
                style: TextStyle(
                  color: active
                      ? const Color(0xFF22C55E)
                      : const Color(0xFF64748B),
                  fontSize: 11.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivationCard(
    BuildContext context,
    PlanController controller,
    PlanProgressModel plan,
  ) {
    final action = controller.nextAction;
    final busy = controller.busyAction.value;
    final issues = plan.complianceReady
        ? const <String>[]
        : plan.complianceMessages.values.toList();

    Widget button(
      String label,
      String key,
      VoidCallback onTap, {
      bool outlined = false,
    }) {
      final loading = busy == key;
      final child = loading
          ? SizedBox(
              width: 18.r,
              height: 18.r,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label);
      final style = ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(double.infinity, 44.h)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
        ),
      );
      final onPressed = busy.isEmpty ? onTap : null;
      return Padding(
        padding: EdgeInsets.only(top: 10.h),
        child: outlined
            ? OutlinedButton(onPressed: onPressed, style: style, child: child)
            : FilledButton(
                onPressed: onPressed,
                style: style.copyWith(
                  backgroundColor: const WidgetStatePropertyAll(
                    Color(0xFF2563EB),
                  ),
                ),
                child: child,
              ),
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Messaging Activation',
                style: TextStyle(
                  color: const Color(0xFF0F172A),
                  fontSize: 14.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${plan.percentage}%',
                style: TextStyle(
                  color: const Color(0xFF2563EB),
                  fontSize: 12.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.r),
            child: LinearProgressIndicator(
              value: plan.percentage / 100,
              minHeight: 8.h,
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF2563EB),
              ),
              backgroundColor: const Color(0xFFEFF6FF),
            ),
          ),
          if (plan.activationMessage.isNotEmpty) ...[
            SizedBox(height: 10.h),
            Text(
              plan.activationMessage,
              style: TextStyle(
                color: const Color(0xFF64748B),
                fontSize: 12.sp,
                fontFamily: 'Inter',
                height: 1.5,
              ),
            ),
          ],
          SizedBox(height: 8.h),
          ...plan.steps.map(
            (step) => Padding(
              padding: EdgeInsets.only(top: 8.h),
              child: Row(
                children: [
                  Icon(
                    step.completed
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    size: 18.r,
                    color: step.completed
                        ? const Color(0xFF22C55E)
                        : const Color(0xFFCBD5E1),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(
                      step.title,
                      style: TextStyle(
                        color: const Color(0xFF475569),
                        fontSize: 13.sp,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (issues.isNotEmpty) ...[
            SizedBox(height: 12.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(12.r),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final issue in issues.take(5))
                    Padding(
                      padding: EdgeInsets.only(bottom: 4.h),
                      child: Text(
                        '• $issue',
                        style: TextStyle(
                          color: const Color(0xFFB45309),
                          fontSize: 12.sp,
                          fontFamily: 'Inter',
                          height: 1.4,
                        ),
                      ),
                    ),
                  if (issues.length > 5)
                    Text(
                      '+ ${issues.length - 5} more',
                      style: TextStyle(
                        color: const Color(0xFFB45309),
                        fontSize: 12.sp,
                        fontFamily: 'Inter',
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (action == ActivationAction.subscribe)
            button(
              'Subscribe to Chesera Pro',
              'subscribe',
              () => context.push(AppRoutes.paywall),
            ),
          if (action == ActivationAction.paySetupFee)
            Padding(
              padding: EdgeInsets.only(top: 10.h),
              child: Text(
                'Pay the one-time setup fee above to activate your number.',
                style: TextStyle(
                  color: const Color(0xFF64748B),
                  fontSize: 12.sp,
                  fontFamily: 'Inter',
                ),
              ),
            ),
          if (action == ActivationAction.waitForTrialEnd)
            Padding(
              padding: EdgeInsets.only(top: 10.h),
              child: Text(
                'Number setup opens after your free trial ends and your first payment goes through.',
                style: TextStyle(
                  color: const Color(0xFF2563EB),
                  fontSize: 12.sp,
                  fontFamily: 'Inter',
                  height: 1.4,
                ),
              ),
            ),
          if (action == ActivationAction.editBusiness)
            button(
              'Complete Business Details',
              'edit',
              () => context.push(AppRoutes.businessSetup),
            ),
          if (action == ActivationAction.createProfile)
            button(
              'Create Sender Profile',
              'profile',
              controller.createSenderProfile,
            ),
          if (action == ActivationAction.completeProfile)
            button(
              'Complete Sender Profile',
              'complete',
              controller.completeSenderProfile,
            ),
          if (action == ActivationAction.createCampaign)
            button(
              'Submit 10DLC Campaign',
              'campaign',
              controller.createCampaign,
            ),
          if (controller.canSync)
            button(
              'Refresh Status',
              'sync',
              controller.syncStatus,
              outlined: true,
            ),
        ],
      ),
    );
  }

  Widget _buildUsageCard(UsageSummaryModel? usage, int leadsCaptured) {
    final totals = usage?.totals;
    String n(int? v) => v == null ? '—' : formatCredits(v);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "This Period's Usage",
            style: TextStyle(
              color: const Color(0xFF0F172A),
              fontSize: 14.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 16.h),
          _usageRow(
            'Leads used',
            n(totals?.creditsUsed),
            const Color(0xFF2563EB),
          ),
          _usageRow(
            'Messages sent',
            n(totals?.messagesSent),
            const Color(0xFF7C3AED),
          ),
          _usageRow(
            'Messages received',
            n(totals?.messagesReceived),
            const Color(0xFF0EA5E9),
          ),
          _usageRow(
            'Total leads (all time)',
            '$leadsCaptured',
            const Color(0xFF22C55E),
          ),
          // Messages aren't charged any more, so there is no per-type cost
          // breakdown; a lead is counted once per person per month.
        ],
      ),
    );
  }

  Widget _usageRow(String title, String value, Color color) => Padding(
    padding: EdgeInsets.only(bottom: 10.h),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            color: const Color(0xFF475569),
            fontSize: 13.sp,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 12.sp,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _buildFeaturesCard(List<String> catalogFeatures) {
    if (catalogFeatures.isEmpty) return const SizedBox.shrink();
    final features = catalogFeatures;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Included Features',
            style: TextStyle(
              color: const Color(0xFF0F172A),
              fontSize: 14.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 12.h),
          ...features.map(
            (feature) => Padding(
              padding: EdgeInsets.only(bottom: 10.h),
              child: Row(
                children: [
                  Container(
                    width: 20.w,
                    height: 20.w,
                    decoration: const ShapeDecoration(
                      color: Color(0xFFF0FDF4),
                      shape: CircleBorder(),
                    ),
                    child: Icon(
                      Icons.check,
                      color: const Color(0xFF22C55E),
                      size: 12.sp,
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Text(
                      feature,
                      style: TextStyle(
                        color: const Color(0xFF475569),
                        fontSize: 13.sp,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
