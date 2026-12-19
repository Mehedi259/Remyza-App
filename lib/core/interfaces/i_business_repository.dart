import '../../data/models/business_models.dart';

abstract class IBusinessRepository {
  Future<List<LookupItem>> getBusinessTypes();
  Future<List<LookupItem>> getIndustries();

  /// `POST /business/profile/setup/` (multipart when a logo is provided).
  Future<BusinessProfileModel> setupProfile(
    Map<String, dynamic> fields, {
    List<int>? logoBytes,
    String? logoFilename,
  });

  /// Returns `null` when the user has no business profile yet.
  Future<BusinessProfileModel?> getProfile();
  Future<BusinessProfileModel> updateProfile(Map<String, dynamic> fields);

  // ─── Sent.dm messaging activation (paid subscription required) ──────────
  Future<SentDmActionResult> createSenderProfile();
  Future<SentDmActionResult> syncSenderProfile();
  Future<SentDmActionResult> completeSenderProfile();
  Future<SentDmActionResult> createCampaign();
  Future<WhatsAppConfigModel?> getWhatsAppConfig();
  Future<SentDmActionResult> connectWhatsApp({
    required String wabaId,
    required String phoneNumberId,
    required String accessToken,
  });
}
