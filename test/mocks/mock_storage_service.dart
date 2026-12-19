import 'package:remyza/core/interfaces/i_storage_service.dart';

class MockStorageService implements IStorageService {
  MockStorageService({bool loggedIn = false}) {
    if (loggedIn) {
      _access = 'test-access';
      _refresh = 'test-refresh';
    }
  }

  String? _access;
  String? _refresh;
  final Map<String, String> values = {};

  @override
  String? get accessToken => _access;

  @override
  String? get refreshToken => _refresh;

  @override
  bool get hasSession => (_access ?? '').isNotEmpty;

  @override
  Future<void> saveTokens({required String access, required String refresh}) async {
    _access = access;
    _refresh = refresh;
  }

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}
