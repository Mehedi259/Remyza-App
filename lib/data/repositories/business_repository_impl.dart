import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_endpoints.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/interfaces/i_business_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/business_models.dart';

class BusinessRepositoryImpl implements IBusinessRepository {
  final ApiClient _api;

  BusinessRepositoryImpl(this._api);

  @override
  Future<List<LookupItem>> getBusinessTypes() =>
      _lookup(ApiEndpoints.businessTypes);

  @override
  Future<List<LookupItem>> getIndustries() => _lookup(ApiEndpoints.industries);

  Future<List<LookupItem>> _lookup(String path) async {
    final data = ApiClient.unwrap(await _api.get(path, auth: false));
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => LookupItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<BusinessProfileModel> setupProfile(
    Map<String, dynamic> fields, {
    List<int>? logoBytes,
    String? logoFilename,
  }) async {
    final dynamic body;
    if (logoBytes != null) {
      body = await _api.multipart(
        'POST',
        ApiEndpoints.businessSetup,
        fields: _formFields(fields),
        files: [
          () async => http.MultipartFile.fromBytes(
            'logo',
            logoBytes,
            filename: logoFilename ?? 'logo.png',
          ),
        ],
      );
    } else {
      body = await _api.post(ApiEndpoints.businessSetup, body: fields);
    }
    return BusinessProfileModel(_asMap(ApiClient.unwrap(body)));
  }

  @override
  Future<BusinessProfileModel?> getProfile() async {
    try {
      final data = _asMap(ApiClient.unwrap(await _api.get(ApiEndpoints.businessProfile)));
      return BusinessProfileModel(data.obj('business_profile'));
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  @override
  Future<BusinessProfileModel> updateProfile(Map<String, dynamic> fields) async {
    final body = await _api.patch(ApiEndpoints.businessProfile, body: fields);
    return BusinessProfileModel(_asMap(ApiClient.unwrap(body)));
  }

  @override
  Future<SentDmActionResult> createSenderProfile() =>
      _action(ApiEndpoints.sentdmProfileCreate);

  @override
  Future<SentDmActionResult> syncSenderProfile() =>
      _action(ApiEndpoints.sentdmProfileSync);

  @override
  Future<SentDmActionResult> completeSenderProfile() =>
      _action(ApiEndpoints.sentdmProfileComplete);

  @override
  Future<SentDmActionResult> createCampaign() =>
      _action(ApiEndpoints.sentdmCampaignCreate);

  @override
  Future<WhatsAppConfigModel?> getWhatsAppConfig() async {
    try {
      final data = ApiClient.unwrap(await _api.get(ApiEndpoints.sentdmWhatsAppConnect));
      return WhatsAppConfigModel.fromJson(_asMap(data));
    } on ApiException catch (e) {
      if (e.isNotFound || e.isForbidden) return null;
      rethrow;
    }
  }

  @override
  Future<SentDmActionResult> connectWhatsApp({
    required String wabaId,
    required String phoneNumberId,
    required String accessToken,
  }) => _action(
    ApiEndpoints.sentdmWhatsAppConnect,
    body: {
      'waba_id': wabaId,
      'phone_number_id': phoneNumberId,
      'access_token': accessToken,
    },
  );

  Future<SentDmActionResult> _action(String path, {Map<String, dynamic>? body}) async {
    final response = _asMap(await _api.post(path, body: body ?? const {}));
    return SentDmActionResult(
      message: response.str('message'),
      data: response.obj('data'),
    );
  }

  /// Multipart form values must be strings; JSON fields are encoded.
  Map<String, String> _formFields(Map<String, dynamic> fields) => {
    for (final e in fields.entries)
      if (e.value != null)
        e.key: e.value is Map || e.value is List
            ? jsonEncode(e.value)
            : e.value.toString(),
  };

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}
