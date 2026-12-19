import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';

class MessageModel {
  final String id;
  final String text;
  final String time;
  final bool isMe;
  final bool isSentByAi;
  final String? senderName;
  final DateTime? createdAt;
  final String status;

  const MessageModel({
    required this.id,
    required this.text,
    required this.time,
    required this.isMe,
    this.isSentByAi = false,
    this.senderName,
    this.createdAt,
    this.status = '',
  });

  /// Parses a backend `LeadMessage` (`/leads/{id}/conversation/`).
  factory MessageModel.fromJson(Map<String, dynamic> json) {
    final createdAt = DateFormatter.parse(json['created_at']);
    return MessageModel(
      id: json.str('id'),
      text: json.str('content'),
      time: DateFormatter.time(createdAt),
      isMe: json.str('direction') == 'outbound',
      isSentByAi: json.boolean('is_ai_generated'),
      createdAt: createdAt,
      status: json.str('status'),
    );
  }

  /// Parses a Sent.dm `message` from a send response (`sentdm/messages/send/`
  /// or the demo send). [fallbackText] is used when the body is missing.
  factory MessageModel.fromSent(Map<String, dynamic> message, String fallbackText) {
    final createdAt = DateFormatter.parse(message['created_at']) ?? DateTime.now();
    return MessageModel(
      id: message.str('id').isEmpty
          ? 'local_${createdAt.millisecondsSinceEpoch}'
          : 'sent_${message.str('id')}',
      text: message.str('body').isEmpty ? fallbackText : message.str('body'),
      time: DateFormatter.time(createdAt),
      isMe: true,
      createdAt: createdAt,
      status: message.str('status'),
    );
  }
}
