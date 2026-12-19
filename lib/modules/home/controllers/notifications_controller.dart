import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_notification_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/notification_model.dart';

class NotificationsController extends GetxController {
  final INotificationRepository _repository = Get.find<INotificationRepository>();

  final RxList<NotificationModel> notifications = <NotificationModel>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isLoadingMore = false.obs;

  int _page = 1;
  bool _hasMore = false;

  bool get hasUnread => notifications.any((n) => !n.isRead);

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    try {
      isLoading.value = notifications.isEmpty;
      final page = await _repository.getNotifications();
      _page = 1;
      _hasMore = page.hasMore;
      notifications.assignAll(page.results);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || isLoadingMore.value) return;
    try {
      isLoadingMore.value = true;
      final page = await _repository.getNotifications(page: _page + 1);
      _page++;
      _hasMore = page.hasMore;
      notifications.addAll(page.results);
    } catch (e) {
      Get.log('Error loading more notifications: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  Future<void> markRead(NotificationModel notification) async {
    if (notification.isRead) return;
    final index = notifications.indexOf(notification);
    if (index != -1) notifications[index] = notification.copyWith(isRead: true);
    try {
      await _repository.markRead(notification.id);
    } catch (e) {
      Get.log('Error marking notification read: $e');
    }
  }

  Future<void> markAllRead() async {
    try {
      await _repository.markAllRead();
      notifications.assignAll(notifications.map((n) => n.copyWith(isRead: true)));
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  Future<void> clearRead() async {
    try {
      await _repository.clearRead();
      notifications.removeWhere((n) => n.isRead);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }
}
