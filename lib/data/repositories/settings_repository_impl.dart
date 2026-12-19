import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/constants/api_endpoints.dart';
import '../../core/interfaces/i_settings_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/settings_models.dart';
import '../models/user_model.dart';

class SettingsRepositoryImpl implements ISettingsRepository {
  final ApiClient _api;

  SettingsRepositoryImpl(this._api);

  @override
  Future<UserModel> getMe() async {
    final data = _map(ApiClient.unwrap(await _api.get(ApiEndpoints.me)));
    return UserModel.fromJson(data.obj('user'));
  }

  @override
  Future<UserModel> updateMe(
    Map<String, String> fields, {
    File? profilePicture,
  }) async {
    final dynamic body;
    if (profilePicture != null) {
      body = await _api.multipart(
        'PATCH',
        ApiEndpoints.me,
        fields: fields,
        files: [
          () => http.MultipartFile.fromPath('profile_picture', profilePicture.path),
        ],
      );
    } else {
      body = await _api.patch(ApiEndpoints.me, body: fields);
    }
    final data = _map(ApiClient.unwrap(body));
    return UserModel.fromJson(data.containsKey('user') ? data.obj('user') : data);
  }

  @override
  Future<CheseraNumberModel> getCheseraNumber() async => CheseraNumberModel.fromJson(
    _map(ApiClient.unwrap(await _api.get(ApiEndpoints.cheseraNumber))),
  );

  @override
  Future<PlanProgressModel> getPlanAndProgress() async => PlanProgressModel.fromJson(
    _map(ApiClient.unwrap(await _api.get(ApiEndpoints.planAndProgress))),
  );

  @override
  Future<BusinessSettingsModel> getBusinessSettings() async =>
      BusinessSettingsModel.fromJson(
        _map(ApiClient.unwrap(await _api.get(ApiEndpoints.businessSettings))),
      );

  @override
  Future<BusinessSettingsModel> updateBusinessSettings(
    Map<String, dynamic> fields,
  ) async => BusinessSettingsModel.fromJson(
    _map(ApiClient.unwrap(await _api.patch(ApiEndpoints.businessSettings, body: fields))),
  );

  @override
  Future<NotificationSettingsModel> getNotificationSettings() async =>
      NotificationSettingsModel.fromJson(
        _map(ApiClient.unwrap(await _api.get(ApiEndpoints.notificationSettings))),
      );

  @override
  Future<NotificationSettingsModel> setAllNotifications(bool enabled) async =>
      NotificationSettingsModel.fromJson(
        _map(
          ApiClient.unwrap(
            await _api.patch(
              ApiEndpoints.notificationSettingsAll,
              body: {'all_notification': enabled},
            ),
          ),
        ),
      );

  @override
  Future<NotificationSettingsModel> toggleNotification(
    String field,
    bool value,
  ) async => NotificationSettingsModel.fromJson(
    _map(
      ApiClient.unwrap(
        await _api.patch(
          ApiEndpoints.notificationSettingsToggle,
          body: {'field': field, 'value': value},
        ),
      ),
    ),
  );

  @override
  Future<WelcomeMessageState> getWelcomeMessage() async => WelcomeMessageState.fromJson(
    _map(ApiClient.unwrap(await _api.get(ApiEndpoints.welcomeMessage))),
  );

  @override
  Future<void> selectWelcomeTemplate(String templateKey) async {
    await _api.patch(ApiEndpoints.welcomeMessage, body: {'template': templateKey});
  }

  @override
  Future<String> structureMessage({
    required String tone,
    required String message,
  }) async {
    final data = _map(
      ApiClient.unwrap(
        await _api.post(
          ApiEndpoints.aiStructureMessage,
          body: {'tone': tone.toLowerCase(), 'msg': message},
        ),
      ),
    );
    return data.str('structured_msg');
  }

  @override
  Future<List<FaqModel>> getFaqs() async {
    final data = await _api.get(ApiEndpoints.faqs);
    final list = data is List ? data : (_map(data)['results'] as List? ?? const []);
    return list
        .whereType<Map>()
        .map((e) => FaqModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<String?> getTerms() => _legal(ApiEndpoints.terms);

  @override
  Future<String?> getPrivacy() => _legal(ApiEndpoints.privacy);

  Future<String?> _legal(String path) async {
    final content = _map(await _api.get(path)).str('content');
    return content.trim().isEmpty ? null : content;
  }

  @override
  Future<void> submitFeedback({
    required String subject,
    required String email,
    required String message,
    File? attachment,
  }) async {
    await _api.multipart(
      'POST',
      ApiEndpoints.feedbackSubmit,
      fields: {'subject': subject, 'email': email, 'message': message},
      files: [
        if (attachment != null)
          () => http.MultipartFile.fromPath('attachment', attachment.path),
      ],
    );
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}
