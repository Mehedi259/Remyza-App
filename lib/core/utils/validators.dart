class Validators {
  Validators._();

  /// Builds an E.164 number (`+15550123456`) from a dial code and a local
  /// number. A number already starting with `+` is only cleaned up.
  static String toE164(String dialCode, String number) {
    final cleaned = number.trim().replaceAll(RegExp(r'[\s\-().]'), '');
    if (cleaned.startsWith('+')) return cleaned;
    final code = dialCode.replaceAll(RegExp(r'\D'), '');
    final local = cleaned.replaceFirst(RegExp(r'^0+'), '');
    return '+$code$local';
  }

  static bool isE164(String value) =>
      RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(value.trim());

  static bool isEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
}
