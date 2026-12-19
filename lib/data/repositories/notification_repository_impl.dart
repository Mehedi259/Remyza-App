import '../../core/constants/api_endpoints.dart';
import '../../core/interfaces/i_notification_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/notification_model.dart';
import '../models/paginated.dart';

class NotificationRepositoryImpl implements INotificationRepository {
  final ApiClient _api;

  NotificationRepositoryImpl(this._api);

  @override
  Future<Paginated<NotificationModel>> getNotifications({int page = 1}) async =>
      Paginated.fromJson(
        await _api.get(ApiEndpoints.notifications, query: {'page': page}),
        NotificationModel.fromJson,
      );

  @override
  Future<int> getUnreadCount() async {
    final body = await _api.get(ApiEndpoints.notificationsUnreadCount);
    return body is Map ? Map<String, dynamic>.from(body).integer('unread_count') : 0;
  }

  @override
  Future<void> markRead(String id) => _api.post(ApiEndpoints.notificationMarkRead(id));

  @override
  Future<void> markAllRead() => _api.post(ApiEndpoints.notificationsMarkAllRead);

  @override
  Future<void> clearRead() => _api.delete(ApiEndpoints.notificationsClearRead);
}
