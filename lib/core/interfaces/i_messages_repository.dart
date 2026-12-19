import '../../data/models/conversation_model.dart';
import '../../data/models/message_model.dart';
import '../../data/models/paginated.dart';

class MessagesPage {
  final List<MessageModel> messages;

  /// Backend page number of [messages]; pages are ordered oldest first, so
  /// older messages live on `page - 1`.
  final int page;

  const MessagesPage({required this.messages, required this.page});

  bool get hasOlder => page > 1;
}

abstract class IMessagesRepository {
  /// Inbox rows. Conversation ids are **lead ids**.
  Future<Paginated<ConversationModel>> getConversations({
    String? stage,
    String? search,
    int page = 1,
  });

  /// Latest messages when [page] is null, otherwise that page.
  Future<MessagesPage> getMessages(String leadId, {int? page});

  /// Sends an SMS/RCS through Sent.dm to an E.164 number.
  ///
  /// [idempotencyKey] is sent as `Idempotency-Key`; pass the same key when
  /// retrying the same failed message. A fresh key is generated otherwise.
  Future<MessageModel> sendMessage(
    String toPhone,
    String text, {
    String? idempotencyKey,
  });

  /// Turns AI auto-reply on or off for a lead (`PATCH /leads/{id}/`).
  Future<void> setAiAutoReply(String leadId, bool enabled);

  /// Clears the lead's unread count (`POST /leads/{id}/mark-read/`).
  Future<void> markRead(String leadId);
}
