import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import '../../../data/models/conversation_model.dart';
import 'feed_item.dart';

/// The latest conversations from the inbox, newest first.
class ActivityFeed extends StatelessWidget {
  final List<ConversationModel> items;
  final bool isLoading;

  const ActivityFeed({super.key, required this.items, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 26.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Activity',
            style: TextStyle(
              color: const Color(0xFF021649),
              fontSize: 18.sp,
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              height: 1.56,
            ),
          ),
          SizedBox(height: 12.h),
          if (isLoading && items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16.h),
              child: const Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            _empty()
          else
            Column(
              spacing: 8.h,
              children: [
                for (final c in items)
                  FeedItem(
                    initials: c.initials,
                    avatarColor: c.avatarColor,
                    name: c.name,
                    time: c.time,
                    message: c.lastMessage.isEmpty
                        ? 'No messages yet'
                        : c.lastMessage,
                    onTap: () => context.push('/chat/${c.id}'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _empty() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: ShapeDecoration(
        color: const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(
          side: const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(8.r),
        ),
      ),
      child: Text(
        'No activity yet. Messages from your leads will show up here.',
        style: TextStyle(
          color: const Color(0xFF64748B),
          fontSize: 14.sp,
          fontFamily: 'Inter',
          height: 1.43,
        ),
      ),
    );
  }
}
