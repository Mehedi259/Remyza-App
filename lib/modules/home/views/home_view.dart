import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_routes.dart';
import '../../billing/widgets/demo_card.dart';
import '../../billing/widgets/low_credits_banner.dart';
import '../controllers/home_controller.dart';

import '../widgets/greeting_banner.dart';
import '../widgets/stats_row.dart';
import '../widgets/recent_leads_section.dart';
import '../widgets/activity_feed.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(HomeController());
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refreshData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: 16.h, bottom: 240.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Obx(
                        () => GreetingBanner(title: controller.greeting),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(right: 18.w),
                      child: Obx(
                        () => IconButton(
                          tooltip: 'Notifications',
                          onPressed: () async {
                            await context.push(AppRoutes.notifications);
                            controller.loadUnreadCount();
                          },
                          icon: Badge(
                            isLabelVisible:
                                controller.unreadNotifications.value > 0,
                            label: Text(
                              '${controller.unreadNotifications.value}',
                            ),
                            child: Icon(
                              Icons.notifications_none_rounded,
                              size: 26.r,
                              color: const Color(0xFF021649),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 16.h),
                // Billing: trial demo, low/empty credits, paused follow-ups.
                const DemoCard(),
                const LowCreditsBanner(),
                SizedBox(height: 24.h),
                Obx(
                  () => StatsRow(
                    totalLeads: controller.stats.value.total,
                    activeLeads: controller.activeLeads,
                    messagesSent: controller.stats.value.messagesSent,
                    aiReplies: controller.stats.value.aiReplies,
                  ),
                ),
                SizedBox(height: 24.h),
                Obx(
                  () => RecentLeadsSection(
                    hot: controller.stats.value.hot,
                    warm: controller.stats.value.warm,
                    cold: controller.stats.value.cold,
                  ),
                ),
                SizedBox(height: 24.h),
                Obx(
                  () => ActivityFeed(
                    items: controller.recentActivity.toList(),
                    isLoading: controller.recentActivityLoading.value,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: 80.h), // Above nav bar
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Tooltip(
              message: 'Upload Contacts',
              child: ElevatedButton(
                onPressed: () => context.push(AppRoutes.importContacts),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0249AA),
                  shape: const CircleBorder(),
                  padding: EdgeInsets.all(16.w),
                  elevation: 4,
                  minimumSize: Size(52.w, 52.w),
                ),
                child: const Icon(
                  Icons.upload_file,
                  color: Colors.white,
                  semanticLabel: 'Upload contacts',
                ),
              ),
            ),
            SizedBox(height: 8.h),
            Tooltip(
              message: 'Add Contact',
              child: ElevatedButton(
                onPressed: () => context.push(AppRoutes.contactForm),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0249AA),
                  shape: const CircleBorder(),
                  padding: EdgeInsets.all(16.w),
                  elevation: 4,
                  minimumSize: Size(52.w, 52.w),
                ),
                child: const Icon(
                  Icons.edit,
                  color: Colors.white,
                  semanticLabel: 'Add contact',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
