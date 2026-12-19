import 'package:remyza/core/interfaces/i_notification_repository.dart';
import 'package:remyza/data/models/notification_model.dart';
import 'package:remyza/data/models/paginated.dart';

class MockNotificationRepository implements INotificationRepository {
  final List<NotificationModel> items = [
    NotificationModel.fromJson(const {
      'id': '3f0c2a5e-8f0e-4a4b-9a43-0f8f2e7a9b11',
      'notification_type': 'new_lead',
      'title': 'New lead captured',
      'body': 'John Doe texted your Chesera number.',
      'data': {'lead_id': 1},
      'priority': 'normal',
      'is_read': false,
      'created_at': '2026-10-19T09:13:00Z',
    }),
  ];

  @override
  Future<Paginated<NotificationModel>> getNotifications({int page = 1}) async =>
      Paginated(count: items.length, results: List.of(items));

  @override
  Future<int> getUnreadCount() async => items.where((n) => !n.isRead).length;

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> clearRead() async {}
}
