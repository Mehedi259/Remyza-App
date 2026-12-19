import '../../core/utils/extensions.dart';

/// Business type / industry option from the lookup endpoints.
class LookupItem {
  final int id;
  final String name;

  const LookupItem({required this.id, required this.name});

  factory LookupItem.fromJson(Map<String, dynamic> json) =>
      LookupItem(id: json.integer('id'), name: json.str('name'));
}

/// The organization returned by `GET /me/business-profile/`. The backend
/// has ~60 fields, so the raw map is kept and common ones are exposed.
class BusinessProfileModel {
  final Map<String, dynamic> raw;

  const BusinessProfileModel(this.raw);

  int get id => raw.integer('id');
  String get name => raw.str('name');
  String? get logo {
    final v = raw['logo']?.toString();
    return (v == null || v.isEmpty) ? null : v;
  }

  /// Returned as a *name*; send the lookup id when updating.
  String get businessTypeName => raw.str('business_type');
  String get industryName => raw.str('industry');
  String get onboardingStep => raw.str('onboarding_step');

  String str(String key) => raw.str(key);
  bool flag(String key) => raw.boolean(key);
}

/// Result of a Sent.dm action (profile create/sync/complete, campaign…).
class SentDmActionResult {
  final String message;
  final Map<String, dynamic> data;

  const SentDmActionResult({required this.message, required this.data});
}

/// `GET /sentdm/profiles/whatsapp/connect/`
class WhatsAppConfigModel {
  final String wabaId;
  final String phoneNumberId;
  final bool hasAccessToken;

  const WhatsAppConfigModel({
    this.wabaId = '',
    this.phoneNumberId = '',
    this.hasAccessToken = false,
  });

  factory WhatsAppConfigModel.fromJson(Map<String, dynamic> json) =>
      WhatsAppConfigModel(
        wabaId: json.str('waba_id'),
        phoneNumberId: json.str('phone_number_id'),
        hasAccessToken: json.str('access_token').isNotEmpty,
      );
}
