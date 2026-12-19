import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/storage_keys.dart';
import '../interfaces/i_storage_service.dart';

/// JWTs live in secure storage (Keychain / Keystore); other values in
/// SharedPreferences. Tokens are cached in memory so the router guard and
/// API client can read them synchronously.
class StorageService implements IStorageService {
  StorageService._(this._prefs);

  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  final SharedPreferences _prefs;

  String? _access;
  String? _refresh;

  static Future<StorageService> init() async {
    final service = StorageService._(await SharedPreferences.getInstance());
    try {
      service._access = await _secure.read(key: StorageKeys.accessToken);
      service._refresh = await _secure.read(key: StorageKeys.refreshToken);
    } catch (_) {
      // Unreadable keychain entry (e.g. after reinstall): start logged out.
      await service.clearTokens();
    }
    return service;
  }

  @override
  String? get accessToken => _access;

  @override
  String? get refreshToken => _refresh;

  @override
  bool get hasSession => (_access ?? '').isNotEmpty;

  @override
  Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
    _access = access;
    _refresh = refresh;
    await _secure.write(key: StorageKeys.accessToken, value: access);
    await _secure.write(key: StorageKeys.refreshToken, value: refresh);
  }

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
    try {
      await _secure.delete(key: StorageKeys.accessToken);
      await _secure.delete(key: StorageKeys.refreshToken);
    } catch (_) {}
  }

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async =>
      _prefs.setString(key, value);
}
