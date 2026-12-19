import 'package:remyza/core/interfaces/i_business_repository.dart';
import 'package:remyza/data/models/business_models.dart';

class MockBusinessRepository implements IBusinessRepository {
  Map<String, dynamic>? submitted;
  BusinessProfileModel? profile;

  @override
  Future<List<LookupItem>> getBusinessTypes() async => const [];

  @override
  Future<List<LookupItem>> getIndustries() async => const [
    LookupItem(id: 1, name: 'Software & Technology'),
    LookupItem(id: 2, name: 'Real Estate'),
  ];

  @override
  Future<BusinessProfileModel> setupProfile(
    Map<String, dynamic> fields, {
    List<int>? logoBytes,
    String? logoFilename,
  }) async {
    submitted = fields;
    return profile = BusinessProfileModel({...fields, 'id': 4});
  }

  @override
  Future<BusinessProfileModel?> getProfile() async => profile;

  @override
  Future<BusinessProfileModel> updateProfile(Map<String, dynamic> fields) async {
    submitted = fields;
    return profile = BusinessProfileModel({...?profile?.raw, ...fields});
  }

  static const _ok = SentDmActionResult(message: 'Request accepted.', data: {});

  @override
  Future<SentDmActionResult> createSenderProfile() async => _ok;

  @override
  Future<SentDmActionResult> syncSenderProfile() async => _ok;

  @override
  Future<SentDmActionResult> completeSenderProfile() async => _ok;

  @override
  Future<SentDmActionResult> createCampaign() async => _ok;

  @override
  Future<WhatsAppConfigModel?> getWhatsAppConfig() async => null;

  @override
  Future<SentDmActionResult> connectWhatsApp({
    required String wabaId,
    required String phoneNumberId,
    required String accessToken,
  }) async => _ok;
}
