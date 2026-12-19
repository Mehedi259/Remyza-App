import '../../data/models/user_model.dart';

class AuthResult {
  final UserModel user;
  final bool businessProfileExists;

  const AuthResult({required this.user, required this.businessProfileExists});
}

/// Registration form payload. Kept as an object so the OTP screen can resubmit
/// it to resend the SMS code (the backend has no separate registration resend).
class SignupRequest {
  final String fullName;
  final String email;
  final String phoneNumber;
  final String city;
  final String country;
  final String countryCode;

  const SignupRequest({
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.city,
    required this.country,
    this.countryCode = '',
  });

  Map<String, dynamic> toJson() => {
    'full_name': fullName,
    'email': email,
    'phone_number': phoneNumber,
    'city': city,
    'country': country,
    if (countryCode.isNotEmpty) 'country_code': countryCode,
  };
}

abstract class IAuthRepository {
  /// Registers (or updates an unverified) client and sends a REGISTER OTP by
  /// SMS. Calling it again with the same phone resends the code.
  Future<void> signup(SignupRequest request);

  /// Sends a LOGIN OTP to the account's registered email. Also used for
  /// "resend code". Returns the masked email for display only.
  Future<String> sendLoginOtp(String email);

  /// Verifies the OTP and stores the JWT pair. Pass exactly one identifier:
  /// [phoneNumber] for registration, [email] for login.
  Future<AuthResult> verifyOtp({
    String? phoneNumber,
    String? email,
    required String otp,
  });

  /// The backend has no logout endpoint; this clears local tokens.
  Future<void> logout();

  Future<void> deleteAccount();
}
