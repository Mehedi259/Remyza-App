import 'package:remyza/core/errors/app_exceptions.dart';
import 'package:remyza/core/interfaces/i_auth_repository.dart';
import 'package:remyza/core/interfaces/i_storage_service.dart';

import '../helpers/fake_data_factory.dart';

class MockAuthRepository implements IAuthRepository {
  static const rejectedOtp = '000000';

  MockAuthRepository(this._storage, {this.businessProfileExists = false});

  final IStorageService _storage;
  final bool businessProfileExists;
  final List<String> otpRequests = [];
  final List<({String email, String otp, bool isSignup})> verifications = [];

  @override
  Future<String> signup(SignupRequest request) async {
    otpRequests.add(request.email);
    return _mask(request.email);
  }

  @override
  Future<String> sendLoginOtp(String email) async {
    otpRequests.add(email);
    return _mask(email);
  }

  String _mask(String email) =>
      email.replaceRange(2, email.indexOf('@'), '***');

  @override
  Future<AuthResult> verifyOtp({
    required String email,
    required String otp,
    bool isSignup = false,
  }) async {
    verifications.add((email: email, otp: otp, isSignup: isSignup));
    if (otp == rejectedOtp) {
      throw const ApiException(statusCode: 400, message: 'Invalid OTP.');
    }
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
