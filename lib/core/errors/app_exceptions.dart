/// Error raised for every failed backend call. [message] is always
/// human-readable and safe to show in a snackbar.
class ApiException implements Exception {
  final int? statusCode;
  final String message;

  /// Field name → first error message (validation errors only).
  final Map<String, String> fieldErrors;

  /// SimpleJWT `code` (e.g. `token_not_valid`) when present.
  final String? code;

  /// Decoded response body, when it was JSON.
  final dynamic body;

  const ApiException({
    this.statusCode,
    required this.message,
    this.fieldErrors = const {},
    this.code,
    this.body,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isNetwork => statusCode == null;

  // Billing (backend iap plan §8 / §13.10).
  bool get isPaymentRequired => statusCode == 402;
  bool get isInsufficientCredits => code == 'insufficient_credits';
  bool get isSubscriptionRequired => code == 'subscription_required';
  bool get isSetupFeeRequired => code == 'setup_fee_required';
  bool get isStoreUnavailable =>
      statusCode == 503 || code == 'store_unavailable';

  bool hasField(String field) => fieldErrors.containsKey(field);

  @override
  String toString() => 'ApiException($statusCode): $message';
}
