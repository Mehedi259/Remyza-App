import 'package:remyza/core/interfaces/i_auth_repository.dart';
import 'package:remyza/core/interfaces/i_storage_service.dart';

import '../helpers/fake_data_factory.dart';

class MockAuthRepository implements IAuthRepository {
  MockAuthRepository(this._storage, {this.businessProfileExists = false});

  final IStorageService _storage;
  final bool businessProfileExists;
  final List<String> otpRequests = [];

  @override
  Future<void> signup(SignupRequest request) async =>
      otpRequests.add(request.phoneNumber);

  @override
  Future<String> sendLoginOtp(String email) async {
    otpRequests.add(email);
    return email.replaceRange(2, email.indexOf('@'), '***');
  }

  @override
  Future<AuthResult> verifyOtp({
    String? phoneNumber,
    String? email,
    required String otp,
  }) async {
    await _storage.saveTokens(access: 'access-$otp', refresh: 'refresh-$otp');
    return AuthResult(
      user: FakeData.user,
      businessProfileExists: businessProfileExists,
    );
  }

  @override
  Future<void> logout() => _storage.clearTokens();

  @override
  Future<void> deleteAccount() => _storage.clearTokens();
}
