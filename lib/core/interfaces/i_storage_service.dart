abstract class IStorageService {
  String? get accessToken;
  String? get refreshToken;
  bool get hasSession;

  Future<void> saveTokens({required String access, required String refresh});
  Future<void> clearTokens();

  Future<String?> read(String key);
  Future<void> write(String key, String value);
}
