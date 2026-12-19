import 'package:get/get.dart';
import '../../../core/interfaces/i_leads_repository.dart';
import '../../../core/interfaces/i_messages_repository.dart';
import '../../../core/interfaces/i_notification_repository.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/session_service.dart';
import '../../../data/models/conversation_model.dart';

class HomeController extends GetxController {
  /// How many conversations the Recent Activity feed shows.
  static const recentActivityLimit = 3;

  final ILeadsRepository _leads = Get.find<ILeadsRepository>();
  final IMessagesRepository _messages = Get.find<IMessagesRepository>();
  final INotificationRepository _notifications =
      Get.find<INotificationRepository>();
  final SessionService _session = Get.find<SessionService>();

  final Rx<LeadStats> stats = const LeadStats().obs;
  final RxInt unreadNotifications = 0.obs;

  /// Latest conversations, newest first (the inbox is ordered that way).
  final RxList<ConversationModel> recentActivity = <ConversationModel>[].obs;
  final RxBool recentActivityLoading = true.obs;

  String get greeting {
    final hour = DateTime.now().hour;
    final part = hour < 12
        ? 'Good Morning'
        : hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';
    final name = _session.user.value?.firstName ?? '';
    return name.isEmpty ? part : '$part, $name';
  }

  /// "Active" = hot + warm leads.
  int get activeLeads => stats.value.hot + stats.value.warm;

  @override
  void onInit() {
    super.onInit();
    refreshData();
  }

  Future<void> refreshData() async {
    await Future.wait([
      if (_session.user.value == null) _session.loadMe(),
      _loadStats(),
      _loadRecentActivity(),
      loadUnreadCount(),
      if (Get.isRegistered<CreditsService>())
        Get.find<CreditsService>().refreshAll(),
    ]);
  }

  Future<void> _loadStats() async {
    try {
      stats.value = await _leads.getStats();
    } catch (e) {
      Get.log('Error loading lead stats: $e');
    }
  }

  Future<void> _loadRecentActivity() async {
    try {
      final page = await _messages.getConversations();
      recentActivity.assignAll(page.results.take(recentActivityLimit));
    } catch (e) {
      Get.log('Error loading recent activity: $e');
    } finally {
      recentActivityLoading.value = false;
    }
  }

  Future<void> loadUnreadCount() async {
    try {
      unreadNotifications.value = await _notifications.getUnreadCount();
    } catch (e) {
      Get.log('Error loading unread notifications: $e');
    }
  }
}
