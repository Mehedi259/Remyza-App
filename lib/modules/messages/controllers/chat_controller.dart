import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_billing_repository.dart';
import '../../../../core/interfaces/i_leads_repository.dart';
import '../../../../core/interfaces/i_messages_repository.dart';
import '../../../../core/services/credits_service.dart';
import '../../../../core/utils/billing_prompts.dart';
import '../../../../core/utils/idempotency.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/models/conversation_model.dart';
import '../../../../data/models/lead_model.dart';
import '../../../../data/models/message_model.dart';

class ChatController extends GetxController {
  final showComposer = true.obs;
  final IMessagesRepository _repository;

  /// Lead id — the inbox and chat are keyed by lead.
  final String conversationId;

  ChatController(this._repository, this.conversationId);

  final RxList<MessageModel> messages = <MessageModel>[].obs;
  final Rxn<ConversationModel> conversation = Rxn<ConversationModel>();
  final RxBool isLoading = false.obs;
  final RxBool isSending = false.obs;
  final RxBool isAiAutoReplyEnabled = false.obs;
  final RxDouble score = 0.0.obs;

  /// The trial demo lead: sends go through the demo endpoint (own phone only).
  final RxBool isDemo = false.obs;

  final TextEditingController messageInputController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  static const _pollInterval = Duration(seconds: 15);

  LeadModel? _lead;
  List<MessageModel> _serverMessages = [];
  final List<MessageModel> _localSent = [];
  int _oldestPage = 1;
  bool _loadingOlder = false;
  Timer? _pollTimer;

  /// Idempotency key of the last failed send; reused when the same text is
  /// sent again so a retry is never charged twice.
  String? _retryKey;
  String? _retryText;

  @override
  void onInit() {
    super.onInit();
    scrollController.addListener(_onScroll);
    loadConversationDetails();
    loadMessages();
    _markRead();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _refreshLatest());
  }

  @override
  void onClose() {
    _pollTimer?.cancel();
    messageInputController.dispose();
    scrollController.dispose();
    super.onClose();
  }

  Future<void> loadConversationDetails() async {
    try {
      final lead = await Get.find<ILeadsRepository>().getLeadById(
        conversationId,
      );
      if (lead == null) return;
      _lead = lead;
      conversation.value = ConversationModel(
        id: lead.id,
        name: lead.name,
        phone: lead.phone,
        initials: lead.initials,
        lastMessage: lead.lastMessage,
        time: lead.time,
        isAiActive: lead.aiEnabled,
        leadStatus: lead.status,
        score: lead.score,
        avatarColor: lead.avatarColor,
      );
      isAiAutoReplyEnabled.value = lead.aiEnabled;
      score.value = lead.score;
      isDemo.value = lead.isDemo;
    } catch (e) {
      Get.log('Error loading conversation details: $e');
    }
  }

  Future<void> loadMessages() async {
    try {
      isLoading.value = messages.isEmpty;
      final page = await _repository.getMessages(conversationId);
      _oldestPage = page.page;
      _serverMessages = page.messages;
      _publish();
      _scrollToBottom();
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      Get.log('Error loading messages: $e');
    } finally {
      isLoading.value = false;
    }
  }

  CreditsService? get _credits =>
      Get.isRegistered<CreditsService>() ? Get.find<CreditsService>() : null;

  Future<void> sendMessage() async {
    final text = messageInputController.text.trim();
    if (text.isEmpty || isSending.value) return;
    final phone = _lead?.phone ?? conversation.value?.phone ?? '';
    if (phone.isEmpty) {
      SnackbarHelper.showError('This contact has no phone number.');
      return;
    }
    if (_lead?.isOptedOut == true) {
      SnackbarHelper.showError('This lead has opted out of messages.');
      return;
    }

    final key =
        (_retryText == text ? _retryKey : null) ?? generateIdempotencyKey();
    try {
      isSending.value = true;
      final MessageModel sent;
      if (isDemo.value) {
        final result = await Get.find<IBillingRepository>().sendDemoMessage(
          text,
          idempotencyKey: key,
        );
        sent = result.message;
        _credits?.applyWallet(result.wallet, null);
      } else {
        sent = await _repository.sendMessage(phone, text, idempotencyKey: key);
      }
      _retryKey = null;
      _retryText = null;
      _credits?.refreshWallet();
      messageInputController.clear();
      // App-sent messages are not linked to the lead thread by the backend
      // yet, so keep them locally next to the server history.
      _localSent.add(sent);
      _publish();
      _scrollToBottom();
    } on ApiException catch (e) {
      // Network failures may have reached the server: keep the key for a retry.
      if (e.isNetwork || (e.statusCode ?? 0) >= 500) {
        _retryKey = key;
        _retryText = text;
      }
      if (!BillingPrompts.handleSendError(e)) {
        SnackbarHelper.showError(e.message);
      }
    } finally {
      isSending.value = false;
    }
  }

  /// Saves the AI auto-reply switch on the lead; reverts it if the save fails.
  Future<void> toggleAiAutoReply(bool enabled) async {
    final previous = isAiAutoReplyEnabled.value;
    isAiAutoReplyEnabled.value = enabled;
    try {
      await _repository.setAiAutoReply(conversationId, enabled);
      SnackbarHelper.showSuccess(
        enabled ? 'AI auto-reply is on.' : 'AI auto-reply is paused.',
      );
    } on ApiException catch (e) {
      isAiAutoReplyEnabled.value = previous;
      SnackbarHelper.showError(e.message);
    } catch (_) {
      isAiAutoReplyEnabled.value = previous;
      SnackbarHelper.showError('Could not update AI auto-reply.');
    }
  }

  Future<void> _markRead() async {
    try {
      await _repository.markRead(conversationId);
    } catch (e) {
      Get.log('Error marking conversation read: $e');
    }
  }

  /// Polls the newest page; reloads when a new message arrived.
  Future<void> _refreshLatest() async {
    if (isLoading.value || _loadingOlder) return;
    try {
      final page = await _repository.getMessages(conversationId);
      final lastKnown = _serverMessages.isEmpty
          ? null
          : _serverMessages.last.id;
      final lastNew = page.messages.isEmpty ? null : page.messages.last.id;
      if (lastNew == lastKnown) return;
      _oldestPage = page.page;
      _serverMessages = page.messages;
      _publish();
      _scrollToBottom();
    } catch (_) {}
  }

  void _onScroll() {
    if (scrollController.hasClients &&
        scrollController.position.pixels < 80 &&
        _oldestPage > 1) {
      _loadOlder();
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder) return;
    _loadingOlder = true;
    try {
      final page = await _repository.getMessages(
        conversationId,
        page: _oldestPage - 1,
      );
      final before = scrollController.position.maxScrollExtent;
      _oldestPage = page.page;
      _serverMessages = [...page.messages, ..._serverMessages];
      _publish();
      // Keep the visible message in place after prepending.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        final delta = scrollController.position.maxScrollExtent - before;
        scrollController.jumpTo(scrollController.position.pixels + delta);
      });
    } catch (e) {
      Get.log('Error loading older messages: $e');
    } finally {
      _loadingOlder = false;
    }
  }

  void _publish() {
    final all = [..._serverMessages, ..._localSent]
      ..sort((a, b) {
        final at = a.createdAt, bt = b.createdAt;
        if (at == null || bt == null) return 0;
        return at.compareTo(bt);
      });
    messages.assignAll(all);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }
}
