import 'package:remyza/core/interfaces/i_messages_repository.dart';
import 'package:remyza/data/models/conversation_model.dart';
import 'package:remyza/data/models/message_model.dart';
import 'package:remyza/data/models/paginated.dart';

import '../helpers/fake_data_factory.dart';

class MockMessagesRepository implements IMessagesRepository {
  final List<({String to, String text})> sent = [];
  final List<String?> idempotencyKeys = [];

  /// Thrown by [sendMessage] when set (e.g. a 402 ApiException).
  Object? sendError;

  @override
  Future<Paginated<ConversationModel>> getConversations({
    String? stage,
    String? search,
    int page = 1,
  }) async {
    var items = FakeData.conversations;
    if (stage != null)
      items = items.where((c) => c.leadStatus == stage).toList();
    final query = (search ?? '').toLowerCase();
    if (query.isNotEmpty) {
      final digits = query.replaceAll(RegExp(r'\D'), '');
      items = items
          .where(
            (c) =>
                c.name.toLowerCase().contains(query) ||
                (digits.isNotEmpty && c.phone.contains(digits)),
          )
          .toList();
    }
    return Paginated(count: items.length, results: items);
  }

  @override
  Future<MessagesPage> getMessages(String leadId, {int? page}) async =>
      MessagesPage(messages: FakeData.messages, page: 1);

  @override
  Future<MessageModel> sendMessage(
    String toPhone,
    String text, {
    String? idempotencyKey,
  }) async {
    idempotencyKeys.add(idempotencyKey);
    if (sendError != null) throw sendError!;
    sent.add((to: toPhone, text: text));
    return MessageModel(
      id: 'sent_${sent.length}',
      text: text,
      time: '',
      isMe: true,
      createdAt: DateTime.now(),
    );
  }

  final Map<String, bool> aiEnabled = {};
  final List<String> markedRead = [];

  @override
  Future<void> setAiAutoReply(String leadId, bool enabled) async {
    aiEnabled[leadId] = enabled;
  }

  @override
  Future<void> markRead(String leadId) async {
    markedRead.add(leadId);
  }
}
