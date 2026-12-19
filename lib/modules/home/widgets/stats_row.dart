import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:remyza/core/constants/custom_assets.dart';
import 'stat_card.dart';

class StatsRow extends StatelessWidget {
  final int totalLeads;
  final int activeLeads;

  const StatsRow({super.key, this.totalLeads = 0, this.activeLeads = 0});

  @override
  Widget build(BuildContext context) {
    final format = NumberFormat.compact();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: 26.w),
      child: Row(
        spacing: 8.w,
        children: [
          StatCard(
            iconPath: CustomAssets.totalLeads,
            value: format.format(totalLeads),
            label: 'Total Leads',
          ),
          // TODO(api): no endpoint for messages sent / AI replies counts.
          const StatCard(
            iconPath: CustomAssets.messageSent,
            value: '—',
            label: 'Messages Sent',
          ),
          const StatCard(
            iconPath: CustomAssets.replies,
            value: '—',
            label: 'AI Replies',
          ),
          StatCard(
            iconPath: CustomAssets.activityLeads,
            value: format.format(activeLeads),
            label: 'Active Leads',
          ),
        ],
      ),
    );
  }
}
