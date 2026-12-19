import 'package:flutter/material.dart';
import '../../core/utils/extensions.dart';

class ActivityModel {
  final String id;
  final String title;
  final String description;
  final String time;
  final IconData icon;

  const ActivityModel({
    required this.id,
    required this.title,
    required this.description,
    required this.time,
    required this.icon,
  });

  /// Parses a backend `LeadActivity`.
  factory ActivityModel.fromJson(Map<String, dynamic> json) => ActivityModel(
    id: json.str('id'),
    title: json.str('title'),
    description: json.str('description'),
    time: json.str('time_ago'),
    icon: _icons[json.str('activity_type')] ?? Icons.circle,
  );

  static const Map<String, IconData> _icons = {
    'created': Icons.person_add_alt_1_outlined,
    'message_received': Icons.call_received_rounded,
    'message_sent': Icons.send_outlined,
    'ai_replied': Icons.auto_awesome_outlined,
    'stage_changed': Icons.swap_vert_rounded,
    'tag_added': Icons.label_outline,
    'tag_removed': Icons.label_off_outlined,
    'handoff': Icons.support_agent_outlined,
    'note_added': Icons.note_alt_outlined,
    'follow_up_scheduled': Icons.schedule_outlined,
    'follow_up_sent': Icons.mark_email_read_outlined,
    'follow_up_failed': Icons.error_outline,
  };
}
