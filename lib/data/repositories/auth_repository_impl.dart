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
  Future<void> signup(SignupRequest request) async {
    await _api.post(ApiEndpoints.signup, auth: false, body: request.toJson());
  }

  @override
  Future<String> sendLoginOtp(String email) async {
    final body = await _api.post(
      ApiEndpoints.sendOtp,
      auth: false,
      body: {'email': email},
    );
    final data = ApiClient.unwrap(body);
    final masked = data is Map ? data['email']?.toString() : null;
    return (masked == null || masked.isEmpty) ? email : masked;
  }

  @override
  Future<AuthResult> verifyOtp({
    String? phoneNumber,
    String? email,
    required String otp,
  }) async {
    final hasPhone = phoneNumber != null && phoneNumber.isNotEmpty;
    final hasEmail = email != null && email.isNotEmpty;
    if (hasPhone == hasEmail) {
      throw ArgumentError('Provide exactly one of phoneNumber or email.');
    }
    final body = await _api.post(
      ApiEndpoints.verifyOtp,
      auth: false,
      body: {
        if (hasPhone) 'phone_number': phoneNumber else 'email': email,
        'otp': otp,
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
