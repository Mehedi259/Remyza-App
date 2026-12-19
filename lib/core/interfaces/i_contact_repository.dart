import '../../data/models/contact_model.dart';
import '../../data/models/paginated.dart';

class CsvImportResult {
  final int createdCount;
  final int duplicateCount;
  final int errorCount;

  /// Human-readable row problems, e.g. `Row 4: Contact already exists.`
  final List<String> issues;

  const CsvImportResult({
    required this.createdCount,
    required this.duplicateCount,
    required this.errorCount,
    this.issues = const [],
  });
}

abstract class IContactRepository {
  Future<Paginated<ContactModel>> getContacts({String? search, int page = 1});
  Future<ContactModel> getContact(String id);
  Future<ContactModel> createContact({
    required String phoneNumber,
    String countryCode = '',
    String fullName = '',
    String email = '',
    String businessName = '',
    String notes = '',
  });
  Future<ContactModel> updateContact(String id, Map<String, String> fields);
  Future<void> deleteContact(String id);

  /// Uploads a UTF-8 CSV with a header row.
  Future<CsvImportResult> uploadCsv(List<int> bytes, {String filename = 'contacts.csv'});
}
