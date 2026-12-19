import 'package:flutter/material.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';
import 'lead_model.dart';

class ConversationModel {
  final String id;
  final String name;
  final String phone;
  final String initials;
  final String lastMessage;
  final String time;
  final int unreadCount;
  final bool isAiActive;
  final String leadStatus; // 'hot', 'warm', 'cold'
  final double score; // 0.0 to 1.0
  final Color avatarColor;

  const ConversationModel({
    required this.id,
    required this.name,
    this.phone = '',
    required this.initials,
    required this.lastMessage,
    required this.time,
    this.unreadCount = 0,
    this.isAiActive = false,
    this.leadStatus = 'cold',
    this.score = 0.0,
    required this.avatarColor,
  });

  /// Parses a `/leads/inbox/` row. [id] is the **lead id**; the chat route
  /// uses it to load `/leads/{id}/conversation/`.
  factory ConversationModel.fromInboxJson(Map<String, dynamic> json) {
    final name = json.str('full_name').isNotEmpty
        ? json.str('full_name')
        : json.str('contact_number');
    final last = json.obj('last_message');
    final lastAt =
        DateFormatter.parse(last['created_at']) ??
        DateFormatter.parse(json['last_message_at']);
    return ConversationModel(
      id: json.str('id'),
      name: name,
      phone: json.str('contact_number'),
      initials: name.initials,
      lastMessage: last.str('content'),
      time: DateFormatter.compact(lastAt),
      unreadCount: json.integer('unread_messages'),
      isAiActive: json.boolean('ai_enabled'),
      leadStatus: LeadModel.groupStage(json.str('stage')),
      score: json.integer('score_percentage') / 100,
      avatarColor: name.avatarColor,
    );
  }

  Color get borderColor {
    switch (leadStatus) {
      case 'hot':
        return const Color(0xFFEF4444);
      case 'warm':
        return const Color(0xFFF59E0B);
      case 'cold':
      default:
        return const Color(0xFF2563EB);
    }
  }
}
