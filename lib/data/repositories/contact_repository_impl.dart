import 'package:http/http.dart' as http;

import '../../core/constants/api_endpoints.dart';
import '../../core/interfaces/i_contact_repository.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/contact_model.dart';
import '../models/paginated.dart';

class ContactRepositoryImpl implements IContactRepository {
  final ApiClient _api;

  ContactRepositoryImpl(this._api);

  @override
  Future<Paginated<ContactModel>> getContacts({String? search, int page = 1}) async {
    final body = await _api.get(
      ApiEndpoints.contacts,
      query: {'search': search, 'page': page},
    );
    return Paginated.fromJson(body, ContactModel.fromJson);
  }

  @override
  Future<ContactModel> getContact(String id) async =>
      ContactModel.fromJson(_map(await _api.get(ApiEndpoints.contact(id))));

  @override
  Future<ContactModel> createContact({
    required String phoneNumber,
    String countryCode = '',
    String fullName = '',
    String email = '',
    String businessName = '',
    String notes = '',
  }) async {
    final body = await _api.post(
      ApiEndpoints.contacts,
      body: {
        'phone_number': phoneNumber,
        'country_code': countryCode,
        'full_name': fullName,
        if (email.isNotEmpty) 'email': email,
        'business_name': businessName,
        'notes': notes,
      },
    );
    return ContactModel.fromJson(_map(body));
  }

  @override
  Future<ContactModel> updateContact(String id, Map<String, String> fields) async =>
      ContactModel.fromJson(_map(await _api.patch(ApiEndpoints.contact(id), body: fields)));

  @override
  Future<void> deleteContact(String id) => _api.delete(ApiEndpoints.contact(id));

  @override
  Future<CsvImportResult> uploadCsv(
    List<int> bytes, {
    String filename = 'contacts.csv',
  }) async {
    final data = _map(
      await _api.multipart(
        'POST',
        ApiEndpoints.contactsUploadCsv,
        files: [() async => http.MultipartFile.fromBytes('file', bytes, filename: filename)],
      ),
    );
    return CsvImportResult(
      createdCount: data.integer('created_count'),
      duplicateCount: data.integer('duplicate_count'),
      errorCount: data.integer('error_count'),
      issues: [
        for (final row in [...data.objList('duplicates'), ...data.objList('errors')])
          'Row ${row.str('row')}: ${row.str('reason')}',
      ],
    );
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}
