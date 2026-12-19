import '../../data/models/notification_model.dart';
import '../../data/models/paginated.dart';

abstract class INotificationRepository {
  Future<Paginated<NotificationModel>> getNotifications({int page = 1});
  Future<int> getUnreadCount();
  Future<void> markRead(String id);
  Future<void> markAllRead();
  Future<void> clearRead();
}
