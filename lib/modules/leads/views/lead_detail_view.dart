import '../../../shared/widgets/app_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';

import '../../../../core/interfaces/i_leads_repository.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../data/models/lead_model.dart';
import '../../../../data/models/activity_model.dart';
import '../../../../data/models/message_model.dart';
import '../controllers/lead_detail_controller.dart';
import '../../messages/widgets/date_divider.dart';
import 'package:remyza/core/utils/date_formatter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MAIN VIEW
// ─────────────────────────────────────────────────────────────────────────────
class LeadDetailView extends StatelessWidget {
  final String leadId;
  const LeadDetailView({super.key, required this.leadId});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(
      LeadDetailController(Get.find<ILeadsRepository>(), leadId),
      tag: leadId,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: Obx(() {
        if (controller.isLoading.value) {
          return Center(
            child: LoadingAnimationWidget.staggeredDotsWave(
              color: const Color(0xFF2563EB),
              size: 40.r,
            ),
          );
        }
        final lead = controller.lead.value;
        if (lead == null) {
          return const Center(child: Text('Lead not found'));
        }

        return Column(
          children: [
            // Header
            _Header(lead: lead, controller: controller),
            // Scrollable body
            Expanded(
              child: _MainScrollBody(lead: lead, controller: controller),
            ),
            // Bottom Action Bar
            _BottomBar(lead: lead, controller: controller),
          ],
        );
      }),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HEADER
// ─────────────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  final LeadModel lead;
  final LeadDetailController controller;
  const _Header({required this.lead, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 8.h),
          child: Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (controller.selectedTab.value == 3) {
                    controller.selectTab(0);
                  } else {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  }
                },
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
              Expanded(
                child: Obx(() {
                  final title = controller.selectedTab.value == 3
                      ? 'AI Suggestions'
                      : 'Lead Profile';
                  return Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: const Color(0xFF021649),
                      fontSize: 18.sp,
                      fontFamily: 'NunitoSans',
                      fontWeight: FontWeight.w700,
                      height: 1.11,
                    ),
                  );
                }),
              ),
              SizedBox(width: 32.w),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCROLL BODY (tabs 0-2)
// ─────────────────────────────────────────────────────────────────────────────
class _MainScrollBody extends StatelessWidget {
  final LeadModel lead;
  final LeadDetailController controller;
  const _MainScrollBody({required this.lead, required this.controller});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 16.h),
          // Profile card
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 26.w),
            child: _ProfileCard(lead: lead),
          ),
          SizedBox(height: 16.h),
          // Tab Bar
          _TabBar(controller: controller),
          // Tab content
          Obx(
            () => _buildTabContent(
              controller.selectedTab.value,
              lead,
              controller,
            ),
          ),
          SizedBox(height: 120.h),
        ],
      ),
    );
  }

  Widget _buildTabContent(
    int tab,
    LeadModel lead,
    LeadDetailController controller,
  ) {
    switch (tab) {
      case 0:
        return _ActivityTabContent(lead: lead, controller: controller);
      case 1:
        return _ConversationTabContent(lead: lead, controller: controller);
      case 2:
        return _InfoTabContent(lead: lead);
      default:
        return const SizedBox.shrink();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE CARD
// ─────────────────────────────────────────────────────────────────────────────
class _ProfileCard extends StatelessWidget {
  final LeadModel lead;
  const _ProfileCard({required this.lead});

  @override
  Widget build(BuildContext context) {
    final statusEmoji = lead.status == 'hot'
        ? '🔥'
        : lead.status == 'warm'
        ? '☀️'
        : '❄️';
    final statusLabel = lead.status == 'hot'
        ? 'Hot Lead'
        : lead.status == 'warm'
        ? 'Warm Lead'
        : 'Cold Lead';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.r),
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Avatar + Name + Phone + Status badge
          Column(
            children: [
              // Gradient avatar
              Container(
                width: 72.r,
                height: 72.r,
                decoration: ShapeDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: lead.avatarGradient,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100.r),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  lead.initials,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22.sp,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    height: 1.5,
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                lead.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: const Color(0xFF0F172A),
                  fontSize: 18.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  height: 1.44,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                lead.phone,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: const Color(0xFF64748B),
                  fontSize: 14.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  height: 1.43,
                ),
              ),
              SizedBox(height: 8.h),
              // Status badge — tap to change the lead stage
              GestureDetector(
                onTap: () => _pickStage(context, lead),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 6.h,
                  ),
                  decoration: ShapeDecoration(
                    color: lead.borderColor.withValues(alpha: 0.07),
                    shape: RoundedRectangleBorder(
                      side: BorderSide(width: 1, color: lead.borderColor),
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(statusEmoji, style: TextStyle(fontSize: 14.sp)),
                      SizedBox(width: 6.w),
                      Text(
                        statusLabel,
                        style: TextStyle(
                          color: lead.borderColor,
                          fontSize: 12.sp,
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w500,
                          height: 1.5,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 16.r,
                        color: lead.borderColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          // Stats row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StatCard(
                bg: const Color(0xFFEFF6FF),
                valueColor: const Color(0xFF2563EB),
                value: '${lead.messageCount}',
                label: 'Messages',
                icon: Icons.chat_bubble_outline_rounded,
              ),
              SizedBox(width: 12.w),
              _StatCard(
                bg: const Color(0xFFF0FDF4),
                valueColor: const Color(0xFF22C55E),
                value: '${(lead.responseRate * 100).toInt()}%',
                label: 'Response Rate',
                icon: Icons.trending_up_rounded,
              ),
              SizedBox(width: 12.w),
              _StatCard(
                bg: const Color(0xFFF3E8FF),
                valueColor: const Color(0xFF7C3AED),
                value: '${lead.daysActive}',
                label: 'Days Active',
                icon: Icons.calendar_today_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final Color bg;
  final Color valueColor;
  final String value;
  final String label;
  final IconData icon;
  const _StatCard({
    required this.bg,
    required this.valueColor,
    required this.value,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 90.w,
      padding: EdgeInsets.all(12.r),
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.r),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20.r, color: valueColor),
          SizedBox(height: 8.h),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: valueColor,
              fontSize: 16.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
              height: 1.38,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: valueColor,
              fontSize: 10.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AI INSIGHT CARD
// ─────────────────────────────────────────────────────────────────────────────
class _TabBar extends StatelessWidget {
  final LeadDetailController controller;
  const _TabBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final tabs = ['Activity', 'Conversation', 'Info'];
    return Container(
      color: Colors.white,
      child: Row(
        children: List.generate(tabs.length, (i) {
          return Obx(() {
            final isSelected = controller.selectedTab.value == i;
            return Expanded(
              child: GestureDetector(
                onTap: () => controller.selectTab(i),
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 10.h),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: isSelected
                            ? const Color(0xFF2563EB)
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    tabs[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF64748B),
                      fontSize: 14.sp,
                      fontFamily: 'Inter',
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      height: 1.43,
                    ),
                  ),
                ),
              ),
            );
          });
        }),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 0 – ACTIVITY
// ─────────────────────────────────────────────────────────────────────────────
class _ActivityTabContent extends StatelessWidget {
  final LeadModel lead;
  final LeadDetailController controller;
  const _ActivityTabContent({required this.lead, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(26.w, 20.h, 26.w, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Obx(() {
            final activities = controller.activities;
            if (activities.isEmpty) {
              return Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 40.h),
                  child: Text(
                    'No activities yet',
                    style: TextStyle(
                      color: const Color(0xFF9CA3AF),
                      fontSize: 14.sp,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              );
            }
            return Column(
              children: activities
                  .map((a) => _ActivityBulletItem(activity: a))
                  .toList(),
            );
          }),
          SizedBox(height: 20.h),
          _NoteInput(controller: controller),
          SizedBox(height: 20.h),
        ],
      ),
    );
  }
}

class _NoteInput extends StatelessWidget {
  final LeadDetailController controller;
  const _NoteInput({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller.noteInputController,
            minLines: 1,
            maxLines: 4,
            maxLength: 2000,
            textInputAction: TextInputAction.newline,
            decoration: InputDecoration(
              hintText: 'Add a note about this lead',
              counterText: '',
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14.w,
                vertical: 12.h,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Obx(
          () => IconButton.filled(
            tooltip: 'Save note',
            onPressed: controller.isSavingNote.value
                ? null
                : controller.addNote,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
            ),
            icon: controller.isSavingNote.value
                ? SizedBox(
                    width: 18.r,
                    height: 18.r,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

class _ActivityBulletItem extends StatelessWidget {
  final ActivityModel activity;
  const _ActivityBulletItem({required this.activity});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.only(bottom: 10.h),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey, width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 8.r,
            height: 8.r,
            decoration: const BoxDecoration(
              color: Color(0xFF2563EB),
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity.title,
                  style: TextStyle(
                    color: const Color(0xFF0F172A),
                    fontSize: 14.sp,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w500,
                    height: 1.43,
                  ),
                ),
                if (activity.description.isNotEmpty &&
                    activity.description != activity.title)
                  Text(
                    activity.description,
                    style: TextStyle(
                      color: const Color(0xFF64748B),
                      fontSize: 13.sp,
                      fontFamily: 'Inter',
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            activity.time,
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 12.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 – CONVERSATION
// ─────────────────────────────────────────────────────────────────────────────
class _ConversationTabContent extends StatelessWidget {
  final LeadModel lead;
  final LeadDetailController controller;
  const _ConversationTabContent({required this.lead, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(height: 8.h),
        // Messages
        Obx(() {
          final msgs = controller.messages;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: 26.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < msgs.length; i++) ...[
                  if (msgs[i].createdAt != null &&
                      startsNewDay(msgs.map((m) => m.createdAt).toList(), i))
                    DateDivider(
                      label: DateFormatter.dayLabel(msgs[i].createdAt),
                    ),
                  _BubbleItem(msg: msgs[i], lead: lead),
                ],
              ],
            ),
          );
        }),
        // View Full Conversation link
        Padding(
          padding: EdgeInsets.fromLTRB(26.w, 12.h, 26.w, 0),
          child: GestureDetector(
            onTap: () => _openConversation(context, lead),
            child: Text(
              'View Full Conversation →',
              textAlign: TextAlign.left,
              style: TextStyle(
                color: const Color(0xFF2563EB),
                fontSize: 14.sp,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                height: 1.43,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BubbleItem extends StatelessWidget {
  final MessageModel msg;
  final LeadModel lead;
  const _BubbleItem({required this.msg, required this.lead});

  @override
  Widget build(BuildContext context) {
    final isMe = msg.isMe;
    return Padding(
      padding: EdgeInsets.only(bottom: 14.h),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!isMe)
            Padding(
              padding: EdgeInsets.only(bottom: 4.h),
              child: Text(
                lead.name,
                style: TextStyle(
                  color: const Color(0xFF94A3B8),
                  fontSize: 12.sp,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  height: 1.5,
                ),
              ),
            ),
          Container(
            constraints: BoxConstraints(maxWidth: 294.w),
            padding: EdgeInsets.all(12.r),
            decoration: ShapeDecoration(
              color: isMe ? const Color(0xFF2563EB) : Colors.white,
              shape: RoundedRectangleBorder(
                side: isMe
                    ? BorderSide.none
                    : const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(18.r),
                  topRight: Radius.circular(18.r),
                  bottomLeft: isMe
                      ? Radius.circular(18.r)
                      : Radius.circular(4.r),
                  bottomRight: isMe
                      ? Radius.circular(4.r)
                      : Radius.circular(18.r),
                ),
              ),
            ),
            child: Text(
              msg.text,
              style: TextStyle(
                color: isMe ? Colors.white : const Color(0xFF0F172A),
                fontSize: 14.sp,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                height: 1.43,
              ),
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            msg.isSentByAi ? 'Sent by AI · ${msg.time}' : msg.time,
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 12.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 – INFO
// ─────────────────────────────────────────────────────────────────────────────
class _InfoTabContent extends StatelessWidget {
  final LeadModel lead;
  const _InfoTabContent({required this.lead});

  @override
  Widget build(BuildContext context) {
    final items = [
      _InfoItem(label: 'LEAD SCORE', value: '${(lead.score * 100).toInt()}%'),
      _InfoItem(label: 'SOURCE', value: lead.source),
      _InfoItem(
        label: 'DAYS IN PIPELINE',
        value: '${lead.daysInPipeline} days',
      ),
      _InfoItem(
        label: 'TOTAL MESSAGES',
        value: '${lead.messageCount} messages',
      ),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(26.w, 20.h, 26.w, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: items.map((item) {
          return Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11.sp,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  item.value,
                  style: TextStyle(
                    color: const Color(0xFF0F172A),
                    fontSize: 16.sp,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    height: 1.43,
                  ),
                ),
                SizedBox(height: 12.h),
                Container(
                  height: 1,
                  color: const Color(0xFFF1F5F9),
                  width: double.infinity,
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _InfoItem {
  final String label;
  final String value;
  const _InfoItem({required this.label, required this.value});
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 – AI SUGGESTIONS (Full view, accessed via "View AI Suggestions →")
// ─────────────────────────────────────────────────────────────────────────────
class _BottomBar extends StatelessWidget {
  final LeadModel lead;
  final LeadDetailController controller;
  const _BottomBar({required this.lead, required this.controller});
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(26.w, 12.h, 26.w, 12.h),
      child: AppButton(
        text: 'View Chat',
        onPressed: () => _openConversation(context, lead),
      ),
    ),
  );
}

void _pickStage(BuildContext context, LeadModel lead) {
  const stages = {
    'hot': '🔥  Hot Lead',
    'warm': '☀️  Warm Lead',
    'cold': '❄️  Cold Lead',
  };
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in stages.entries)
            ListTile(
              title: Text(entry.value),
              trailing: lead.status == entry.key
                  ? const Icon(Icons.check, color: Color(0xFF2563EB))
                  : null,
              onTap: () {
                Navigator.of(sheetContext).pop();
                Get.find<LeadDetailController>(
                  tag: lead.id,
                ).updateStage(entry.key);
              },
            ),
        ],
      ),
    ),
  );
}

void _openConversation(BuildContext context, LeadModel lead) {
  // Chat ids are lead ids (`/leads/{id}/conversation/`).
  context.push('/chat/${lead.id}');
}
