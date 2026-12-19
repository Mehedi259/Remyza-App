import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:remyza/core/constants/custom_assets.dart';
import 'stat_card.dart';

class StatsRow extends StatelessWidget {
  final int totalLeads;
  final int activeLeads;
  final int messagesSent;
  final int aiReplies;

  const StatsRow({
    super.key,
    this.totalLeads = 0,
    this.activeLeads = 0,
    this.messagesSent = 0,
    this.aiReplies = 0,
  });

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
          StatCard(
            iconPath: CustomAssets.messageSent,
            value: format.format(messagesSent),
            label: 'Messages Sent',
          ),
          StatCard(
            iconPath: CustomAssets.replies,
            value: format.format(aiReplies),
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
