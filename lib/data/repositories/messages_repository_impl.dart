import '../../core/constants/api_endpoints.dart';
import '../../core/constants/storage_keys.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/interfaces/i_messages_repository.dart';
import '../../core/interfaces/i_storage_service.dart';
import '../../core/utils/extensions.dart';
import '../../core/utils/idempotency.dart';
import '../datasources/api_client.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';
import '../models/paginated.dart';

class MessagesRepositoryImpl implements IMessagesRepository {
  final ApiClient _api;
  final IStorageService _storage;

  MessagesRepositoryImpl(this._api, this._storage);

  static const _pageSize = 50;

  @override
  Future<Paginated<ConversationModel>> getConversations({
    String? stage,
    String? search,
    int page = 1,
  }) async {
    final body = await _api.get(
      ApiEndpoints.leadsInbox,
      query: {'stage': stage, 'search': search, 'page': page},
    );
    return Paginated.fromJson(body, ConversationModel.fromInboxJson);
  }

  @override
  Future<MessagesPage> getMessages(String leadId, {int? page}) async {
    Future<Paginated<MessageModel>> fetch(int p) async => Paginated.fromJson(
      await _api.get(
        ApiEndpoints.leadConversation(leadId),
        query: {'page': p, 'page_size': _pageSize},
      ),
      MessageModel.fromJson,
    );

    if (page != null) {
      return MessagesPage(messages: (await fetch(page)).results, page: page);
    }
    // Messages are ordered oldest first: the newest are on the last page.
    final first = await fetch(1);
    final lastPage = (first.count / _pageSize).ceil();
    if (lastPage <= 1) return MessagesPage(messages: first.results, page: 1);
    return MessagesPage(
      messages: (await fetch(lastPage)).results,
      page: lastPage,
    );
  }

  @override
  Future<MessageModel> sendMessage(
    String toPhone,
    String text, {
    String? idempotencyKey,
  }) async {
    final body = {'to': toPhone, 'text': text, 'channel': 'auto'};
    // One key per send attempt so a network retry is never charged twice.
    final headers = {
      'Idempotency-Key': idempotencyKey ?? generateIdempotencyKey(),
    };
    final sandbox = await _storage.read(StorageKeys.sendMode) == 'sandbox';
    dynamic response;
    try {
      response = await _api.post(
        _sendPath(sandbox),
        body: body,
        headers: headers,
      );
    } on ApiException catch (e) {
      // The server only allows one of the two endpoints depending on
      // SENTDM_SANDBOX_MODE; switch and remember on the mode error.
      if (e.statusCode != 400 || !e.hasField('sandbox')) rethrow;
      await _storage.write(StorageKeys.sendMode, sandbox ? 'live' : 'sandbox');
      response = await _api.post(
        _sendPath(!sandbox),
        body: body,
        headers: headers,
      );
    }

    final data = ApiClient.unwrap(response);
    final message = data is Map
        ? Map<String, dynamic>.from(data).obj('message')
        : <String, dynamic>{};
    return MessageModel.fromSent(message, text);
  }

  String _sendPath(bool sandbox) =>
      sandbox ? ApiEndpoints.sentdmSendSandbox : ApiEndpoints.sentdmSend;

  @override
  Future<void> setAiAutoReply(String leadId, bool enabled) async {
    await _api.patch(ApiEndpoints.lead(leadId), body: {'ai_enabled': enabled});
  }

  @override
  Future<void> markRead(String leadId) async {
    await _api.post(ApiEndpoints.leadMarkRead(leadId));
  }
}
