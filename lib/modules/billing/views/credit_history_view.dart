import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import '../../../core/utils/date_formatter.dart';
import '../../../data/models/billing_models.dart';
import '../controllers/credit_history_controller.dart';
import '../widgets/billing_ui.dart';

/// Ledger history (app plan §7.4).
class CreditHistoryView extends StatefulWidget {
  const CreditHistoryView({super.key});

  @override
  State<CreditHistoryView> createState() => _CreditHistoryViewState();
}

class _CreditHistoryViewState extends State<CreditHistoryView> {
  late final CreditHistoryController controller =
      Get.find<CreditHistoryController>();

  @override
  void dispose() {
    Get.delete<CreditHistoryController>();
    super.dispose();
  }

  static const _labels = {
    HistoryFilter.all: 'All',
    HistoryFilter.purchases: 'Purchases',
    HistoryFilter.usage: 'Usage',
    HistoryFilter.expired: 'Expired',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: billingAppBar(context, 'Credit History'),
      body: Column(
        children: [
          SizedBox(
            height: 48.h,
            child: Obx(
              () => ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: 20.w),
                children: [
                  for (final f in HistoryFilter.values)
                    Padding(
                      padding: EdgeInsets.only(right: 8.w),
                      child: ChoiceChip(
                        label: Text(_labels[f]!),
                        selected: controller.filter.value == f,
                        onSelected: (_) => controller.filter.value = f,
                        selectedColor: BillingColors.blueSoft,
                        labelStyle: billingText(
                          12,
                          weight: FontWeight.w600,
                          color: controller.filter.value == f
                              ? BillingColors.blue
                              : BillingColors.body,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.loading.value) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = controller.visible;
              return RefreshIndicator(
                onRefresh: controller.refreshList,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 300) controller.loadMore();
                    return false;
                  },
                  child: rows.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: 80.h),
                              child: Center(
                                child: Text(
                                  controller.error.value ??
                                      'No credit activity yet.',
                                  style: billingText(
                                    13,
                                    color: BillingColors.muted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.symmetric(
                            horizontal: 20.w,
                            vertical: 8.h,
                          ),
                          itemCount:
                              rows.length +
                              (controller.loadingMore.value ? 1 : 0),
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: BillingColors.border,
                          ),
                          itemBuilder: (_, i) => i >= rows.length
                              ? const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : _TransactionRow(rows[i]),
                        ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow(this.t);

  final CreditTransactionModel t;

  @override
  Widget build(BuildContext context) {
    final color = t.isCredit
        ? BillingColors.green
        : (t.amount == 0 ? BillingColors.muted : BillingColors.red);
    final amount = '${t.isCredit ? '+' : ''}${formatCredits(t.amount)}';
    final description = t.description.isNotEmpty
        ? t.description
        : (t.usageType != null ? usageTypeLabel(t.usageType!) : t.kind);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12.h),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description,
                  style: billingText(
                    13,
                    weight: FontWeight.w600,
                    color: BillingColors.ink,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  [
                    if (t.createdAt != null)
                      DateFormatter.shortDate(t.createdAt),
                    if (t.status == 'reserved') 'Pending',
                  ].join(' · '),
                  style: billingText(11, color: BillingColors.muted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                style: billingText(14, weight: FontWeight.w800, color: color),
              ),
              if (t.waived > 0)
                Text(
                  '${t.waived} waived',
                  style: billingText(11, color: BillingColors.muted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
