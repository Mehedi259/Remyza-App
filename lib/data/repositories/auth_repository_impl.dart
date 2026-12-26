import '../../core/constants/api_endpoints.dart';
import '../../core/interfaces/i_auth_repository.dart';
import '../../core/interfaces/i_storage_service.dart';
import '../../core/utils/extensions.dart';
import '../datasources/api_client.dart';
import '../models/user_model.dart';

class AuthRepositoryImpl implements IAuthRepository {
  final ApiClient _api;
  final IStorageService _storage;

  AuthRepositoryImpl(this._api, this._storage);

  @override
  Future<String> signup(SignupRequest request) async {
    final body = await _api.post(
      ApiEndpoints.signup,
      auth: false,
      body: request.toJson(),
    );
    return _maskedEmail(body, request.email);
  }

  @override
  Future<String> sendLoginOtp(String email) async {
    final body = await _api.post(
      ApiEndpoints.sendOtp,
      auth: false,
      body: {'email': email},
    );
    return _maskedEmail(body, email);
  }

  String _maskedEmail(dynamic body, String email) {
    final data = ApiClient.unwrap(body);
    final masked = data is Map ? data['email']?.toString() : null;
    return (masked == null || masked.isEmpty) ? email : masked;
  }

  @override
  Future<AuthResult> verifyOtp({
    required String email,
    required String otp,
    bool isSignup = false,
  }) async {
    final body = await _api.post(
      ApiEndpoints.verifyOtp,
      auth: false,
      body: {
        'email': email,
        'otp': otp,
        'purpose': isSignup ? 'REGISTER' : 'LOGIN',
      },
    );
    final data = Map<String, dynamic>.from(ApiClient.unwrap(body) as Map);
    await _storage.saveTokens(
      access: data.str('access'),
      refresh: data.str('refresh'),
    );
    return AuthResult(
      user: UserModel.fromJson(data.obj('user')),
      businessProfileExists: data.boolean('business_profile_exists'),
    );
  }

  @override
  Future<void> logout() => _storage.clearTokens();

  @override
  Future<void> deleteAccount() async {
    await _api.delete(ApiEndpoints.me);
    await _storage.clearTokens();
  }
}
