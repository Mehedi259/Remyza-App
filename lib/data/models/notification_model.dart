import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';

class NotificationModel {
  final String id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final String priority;
  final bool isRead;
  final DateTime? createdAt;

  const NotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    this.priority = 'normal',
    this.isRead = false,
    this.createdAt,
  });

  /// Lead referenced by the notification, when the payload carries one.
  String? get leadId => data['lead_id']?.toString();

  String get time => DateFormatter.compact(createdAt);

  NotificationModel copyWith({bool? isRead}) => NotificationModel(
    id: id,
    type: type,
    title: title,
    body: body,
    data: data,
    priority: priority,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
  );

  factory NotificationModel.fromJson(Map<String, dynamic> json) => NotificationModel(
    id: json.str('id'),
    type: json.str('notification_type'),
    title: json.str('title'),
    body: json.str('body'),
    data: json.obj('data'),
    priority: json.str('priority'),
    isRead: json.boolean('is_read'),
    createdAt: DateFormatter.parse(json['created_at']),
  );
}
