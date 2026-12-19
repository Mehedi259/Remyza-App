import 'package:remyza/core/interfaces/i_contact_repository.dart';
import 'package:remyza/data/models/contact_model.dart';
import 'package:remyza/data/models/paginated.dart';

import '../helpers/fake_data_factory.dart';

class MockContactRepository implements IContactRepository {
  final List<ContactModel> contacts = FakeData.contacts;
  List<int>? lastUpload;

  @override
  Future<Paginated<ContactModel>> getContacts({String? search, int page = 1}) async {
    final query = (search ?? '').toLowerCase();
    final items = query.isEmpty
        ? contacts
        : contacts.where((c) => c.name.toLowerCase().contains(query)).toList();
    return Paginated(count: items.length, results: items);
  }

  @override
  Future<ContactModel> getContact(String id) async =>
      contacts.firstWhere((c) => c.id == id);

  @override
  Future<ContactModel> createContact({
    required String phoneNumber,
    String countryCode = '',
    String fullName = '',
    String email = '',
    String businessName = '',
    String notes = '',
  }) async {
    final contact = ContactModel.fromJson({
      ...FakeData.contactJson(
        id: 100 + contacts.length,
        name: fullName,
        phone: phoneNumber,
      ),
      'email': email,
      'business_name': businessName,
      'notes': notes,
    });
    contacts.insert(0, contact);
    return contact;
  }

  @override
  Future<ContactModel> updateContact(String id, Map<String, String> fields) async {
    final index = contacts.indexWhere((c) => c.id == id);
    final updated = contacts[index].copyWith(
      name: fields['full_name'],
      email: fields['email'],
    );
    contacts[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteContact(String id) async => contacts.removeWhere((c) => c.id == id);

  @override
  Future<CsvImportResult> uploadCsv(List<int> bytes, {String filename = 'contacts.csv'}) async {
    lastUpload = bytes;
    return const CsvImportResult(createdCount: 1, duplicateCount: 0, errorCount: 0);
  }
}
