import '../../core/utils/date_formatter.dart';
import '../../core/utils/extensions.dart';

class UserModel {
  final int id;
  final String phoneNumber;
  final String email;
  final String fullName;
  final String city;
  final String country;
  final String countryCode;
  final String timezone;
  final String? profilePicture;
  final String userType;
  final bool isPhoneVerified;
  final DateTime? createdAt;

  const UserModel({
    required this.id,
    required this.phoneNumber,
    this.email = '',
    this.fullName = '',
    this.city = '',
    this.country = '',
    this.countryCode = '',
    this.timezone = '',
    this.profilePicture,
    this.userType = 'CLIENT',
    this.isPhoneVerified = false,
    this.createdAt,
  });

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final picture = json['profile_picture']?.toString();
    return UserModel(
      id: json.integer('id'),
      phoneNumber: json.str('phone_number'),
      email: json.str('email'),
      fullName: json.str('full_name'),
      city: json.str('city'),
      country: json.str('country'),
      countryCode: json.str('country_code'),
      timezone: json.str('timezone'),
      profilePicture: (picture == null || picture.isEmpty) ? null : picture,
      userType: json.str('user_type'),
      isPhoneVerified: json.boolean('is_phone_verified'),
      createdAt: DateFormatter.parse(json['created_at']),
    );
  }
}
