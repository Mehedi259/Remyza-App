import 'package:flutter/material.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';
import 'activity_model.dart';
import 'message_model.dart';

class LeadModel {
  final String id;
  final String name;
  final String initials;
  final String lastMessage;
  final String time;
  final String status; // 'hot', 'warm', 'cold'
  final double score; // 0.0 to 1.0
  final Color avatarColor;
  final String email;
  final String phone;
  final String source;
  final String owner;
  final String createdDate;
  final List<ActivityModel> activities;
  final List<MessageModel> messages;
  final List<String> aiSuggestions;
  final List<String> suggestionTags;
  // Stat card fields
  final int messageCount;
  final double responseRate; // 0.0 to 1.0
  final int daysActive;
  // Detail fields
  final String aiInsight;
  final int daysInPipeline;
  final String bestFollowUpTime;
  // Backend fields
  final String stage; // raw backend stage: cold/warm/hot/new/contacted/qualified/converted/lost
  final int? contactId;
  final String businessName;
  final String notes;
  final bool isOptedOut;
  final bool aiEnabled;
  final DateTime? lastMessageAt;

  /// The trial demo lead ("You (demo)"); its chat sends via the demo endpoint.
  final bool isDemo;

  const LeadModel({
    required this.id,
    required this.name,
    required this.initials,
    required this.lastMessage,
    required this.time,
    required this.status,
    required this.score,
    required this.avatarColor,
    required this.email,
    required this.phone,
    required this.source,
    required this.owner,
    required this.createdDate,
    required this.activities,
    required this.messages,
    required this.aiSuggestions,
    this.suggestionTags = const [],
    this.messageCount = 0,
    this.responseRate = 0.0,
    this.daysActive = 0,
    this.aiInsight = '',
    this.daysInPipeline = 0,
    this.bestFollowUpTime = '',
    this.stage = '',
    this.contactId,
    this.businessName = '',
    this.notes = '',
    this.isOptedOut = false,
    this.aiEnabled = false,
    this.lastMessageAt,
    this.isDemo = false,
  });

  /// Parses a lead from `/leads/`, `/leads/{id}/` or `/leads/inbox/`.
  factory LeadModel.fromJson(Map<String, dynamic> json) {
    final name = json.str('full_name').isNotEmpty
        ? json.str('full_name')
        : json.str('contact_number');
    final stage = json.str('stage');
    final lastMessage = json['last_message'] is Map ? json.obj('last_message') : null;
    final lastMessageAt = DateFormatter.parse(json['last_message_at']);
    final status = groupStage(stage);
    return LeadModel(
      id: json.str('id'),
      name: name,
      initials: name.initials,
      lastMessage: lastMessage?.str('content') ?? '',
      time: DateFormatter.compact(lastMessageAt ?? DateFormatter.parse(json['created_at'])),
      status: status,
      score: json.integer('score_percentage') / 100,
      avatarColor: _statusColor(status),
      email: json.str('email'),
      phone: json.str('contact_number'),
      source: sourceLabel(json.str('source')),
      // TODO(api): no lead owner on the backend (Lead.assigned_to is disabled).
      owner: '',
      createdDate: DateFormatter.longDate(DateFormatter.parse(json['created_at'])),
      activities: json.objList('activities').map(ActivityModel.fromJson).toList(),
      messages: json.objList('conversation').map(MessageModel.fromJson).toList(),
      // TODO(api): no AI suggestion endpoint; kept local.
      aiSuggestions: const [],
      messageCount: json.integer('total_messages'),
      responseRate: json.integer('response_rate') / 100,
      daysActive: json.integer('days_in_pipeline'),
      aiInsight: json.str('summary'),
      daysInPipeline: json.integer('days_in_pipeline'),
      stage: stage,
      contactId: json['contact'] is num ? (json['contact'] as num).toInt() : null,
      businessName: json.str('business_name'),
      notes: json.str('notes'),
      isOptedOut: json.boolean('is_opted_out'),
      aiEnabled: json.boolean('ai_enabled'),
      lastMessageAt: lastMessageAt,
      isDemo: json.boolean('is_demo'),
    );
  }

  /// Backend stages grouped into the Hot / Warm / Cold UI buckets.
  static String groupStage(String stage) {
    switch (stage.toLowerCase()) {
      case 'hot':
        return 'hot';
      case 'warm':
      case 'qualified':
        return 'warm';
      default:
        return 'cold';
    }
  }

  static String sourceLabel(String source) {
    switch (source) {
      case 'manual':
        return 'Manual';
      case 'csv_upload':
        return 'CSV Import';
      case 'auto_capture':
        return 'Auto Capture';
      case 'sentdm':
        return 'SMS';
      default:
        return source;
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'hot':
        return const Color(0xFF26B14E);
      case 'warm':
        return const Color(0xFF3B82F6);
      default:
        return const Color(0xFFEF5744);
    }
  }

  LeadModel copyWith({
    String? id,
    String? name,
    String? initials,
    String? lastMessage,
    String? time,
    String? status,
    double? score,
    Color? avatarColor,
    String? email,
    String? phone,
    String? source,
    String? owner,
    String? createdDate,
    List<ActivityModel>? activities,
    List<MessageModel>? messages,
    List<String>? aiSuggestions,
    List<String>? suggestionTags,
    int? messageCount,
    double? responseRate,
    int? daysActive,
    String? aiInsight,
    int? daysInPipeline,
    String? bestFollowUpTime,
    String? stage,
  }) {
    return LeadModel(
      id: id ?? this.id,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      lastMessage: lastMessage ?? this.lastMessage,
      time: time ?? this.time,
      status: status ?? this.status,
      score: score ?? this.score,
      avatarColor: avatarColor ?? this.avatarColor,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      source: source ?? this.source,
      owner: owner ?? this.owner,
      createdDate: createdDate ?? this.createdDate,
      activities: activities ?? this.activities,
      messages: messages ?? this.messages,
      aiSuggestions: aiSuggestions ?? this.aiSuggestions,
      suggestionTags: suggestionTags ?? this.suggestionTags,
      messageCount: messageCount ?? this.messageCount,
      responseRate: responseRate ?? this.responseRate,
      daysActive: daysActive ?? this.daysActive,
      aiInsight: aiInsight ?? this.aiInsight,
      daysInPipeline: daysInPipeline ?? this.daysInPipeline,
      bestFollowUpTime: bestFollowUpTime ?? this.bestFollowUpTime,
      stage: stage ?? this.stage,
      contactId: contactId,
      businessName: businessName,
      notes: notes,
      isOptedOut: isOptedOut,
      aiEnabled: aiEnabled,
      lastMessageAt: lastMessageAt,
      isDemo: isDemo,
    );
  }

  Color get borderColor {
    switch (status.toLowerCase()) {
      case 'hot':
        return const Color(0xFF26B14E);
      case 'warm':
        return const Color(0xFF3B82F6);
      case 'cold':
      default:
        return const Color(0xFFEF5744);
    }
  }

  List<Color> get avatarGradient {
    switch (status.toLowerCase()) {
      case 'hot':
        return [const Color(0xFF26B14E), const Color(0xFFDEF916)];
      case 'warm':
        return [const Color(0xFF3B82F6), const Color(0xFF60A5FA)];
      case 'cold':
      default:
        return [const Color(0xFFEF5744), const Color(0xFFFF8A80)];
    }
  }
}
