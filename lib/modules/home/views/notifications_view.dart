import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_routes.dart';
import '../../../data/models/notification_model.dart';
import '../../../shared/widgets/setup_form.dart';
import '../controllers/notifications_controller.dart';

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  late final NotificationsController controller;

  @override
  void initState() {
    super.initState();
    // The controller outlives this screen, so reload on every visit or new
    // notifications would not show until the app restarts.
    if (Get.isRegistered<NotificationsController>()) {
      controller = Get.find<NotificationsController>()..load();
    } else {
      controller = Get.put(NotificationsController());
    }
  }

  @override
  Widget build(BuildContext context) {
    final appBar = setupAppBar(context, 'Notifications');
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: appBar.backgroundColor,
        surfaceTintColor: appBar.surfaceTintColor,
        centerTitle: appBar.centerTitle,
        title: appBar.title,
        leading: appBar.leading,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Color(0xFF021649)),
            onSelected: (value) {
              if (value == 'read') controller.markAllRead();
              if (value == 'clear') controller.clearRead();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'read', child: Text('Mark all as read')),
              PopupMenuItem(value: 'clear', child: Text('Clear read')),
            ],
          ),
        ],
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = controller.notifications;
        return RefreshIndicator(
          onRefresh: controller.load,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 300) controller.loadMore();
              return false;
            },
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(height: 160.h),
                      Icon(
                        Icons.notifications_none_rounded,
                        size: 48.r,
                        color: const Color(0xFFD1D5DB),
                      ),
                      SizedBox(height: 12.h),
                      Center(
                        child: Text(
                          'No notifications yet',
                          style: TextStyle(
                            color: const Color(0xFF6B7280),
                            fontSize: 14.sp,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) => _NotificationTile(
                      notification: items[index],
                      onTap: () {
                        final notification = items[index];
                        controller.markRead(notification);
                        final leadId = notification.leadId;
                        if (leadId != null) {
                          context.push(
                            AppRoutes.leadDetail.replaceAll(':id', leadId),
                          );
                        }
                      },
                    ),
                  ),
          ),
        );
      }),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final NotificationModel notification;
  final VoidCallback onTap;

  const _NotificationTile({required this.notification, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: unread ? const Color(0xFFF5F9FF) : Colors.white,
        padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 14.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36.r,
              height: 36.r,
              decoration: const BoxDecoration(
                color: Color(0xFFE8ECFF),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _icon(notification.type),
                size: 18.r,
                color: const Color(0xFF0249AA),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    style: TextStyle(
                      color: const Color(0xFF0F172A),
                      fontSize: 14.sp,
                      fontFamily: 'Inter',
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (notification.body.isNotEmpty) ...[
                    SizedBox(height: 4.h),
                    Text(
                      notification.body,
                      style: TextStyle(
                        color: const Color(0xFF64748B),
                        fontSize: 12.sp,
                        fontFamily: 'Inter',
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Text(
              notification.time,
              style: TextStyle(
                color: const Color(0xFF94A3B8),
                fontSize: 11.sp,
                fontFamily: 'Inter',
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _icon(String type) {
    if (type.contains('lead')) return Icons.person_add_alt_1_outlined;
    if (type.contains('message')) return Icons.chat_bubble_outline;
    if (type.contains('follow_up')) return Icons.schedule_outlined;
    if (type.contains('subscription')) return Icons.workspace_premium_outlined;
    if (type.contains('sentdm') || type.contains('whatsapp')) {
      return Icons.sms_outlined;
    }
    return Icons.notifications_none_rounded;
  }
}
