import 'dart:async';

import 'package:get/get.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_messages_repository.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/models/conversation_model.dart';

class ConversationListController extends GetxController {
  final IMessagesRepository _repository;

  ConversationListController(this._repository);

  final RxList<ConversationModel> conversations = <ConversationModel>[].obs;
  final RxString searchQuery = ''.obs;
  final RxString selectedTab = 'All'.obs;
  final RxBool isLoading = false.obs;
  final RxBool isLoadingMore = false.obs;

  int _page = 1;
  bool _hasMore = false;
  Worker? _searchWorker;

  @override
  void onInit() {
    super.onInit();
    _searchWorker = debounce(
      searchQuery,
      (_) => loadConversations(),
      time: const Duration(milliseconds: 400),
    );
    loadConversations();
  }

  @override
  void onClose() {
    _searchWorker?.dispose();
    super.onClose();
  }

  String? get _stage => selectedTab.value.toLowerCase() == 'hot' ? 'hot' : null;

  Future<void> loadConversations() async {
    try {
      isLoading.value = conversations.isEmpty;
      final page = await _repository.getConversations(
        stage: _stage,
        search: searchQuery.value.trim(),
      );
      _page = 1;
      _hasMore = page.hasMore;
      conversations.assignAll(page.results);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      Get.log('Error loading conversations: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || isLoadingMore.value) return;
    try {
      isLoadingMore.value = true;
      final page = await _repository.getConversations(
        stage: _stage,
        search: searchQuery.value.trim(),
        page: _page + 1,
      );
      _page++;
      _hasMore = page.hasMore;
      conversations.addAll(page.results);
    } catch (e) {
      Get.log('Error loading more conversations: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  /// Hot and search are filtered by the server; Unread is filtered here
  /// because the backend has no unread filter.
  List<ConversationModel> get filteredConversations {
    final tab = selectedTab.value.toLowerCase();
    if (tab == 'unread') {
      return conversations.where((c) => c.unreadCount > 0).toList();
    }
    return conversations.toList();
  }

  /// Most pages loaded to complete the client-side Unread filter.
  static const _maxUnreadPages = 10;

  Future<void> changeTab(String tab) async {
    final wasHot = selectedTab.value.toLowerCase() == 'hot';
    selectedTab.value = tab;
    if (wasHot != (tab.toLowerCase() == 'hot')) {
      conversations.clear();
      await loadConversations();
    }
    // Unread is filtered on the device, so it needs every page, not just
    // the first one.
    if (tab.toLowerCase() == 'unread') {
      for (var i = 0; i < _maxUnreadPages && _hasMore; i++) {
        await loadMore();
      }
    }
  }

  void setSearchQuery(String val) {
    searchQuery.value = val;
  }
}
