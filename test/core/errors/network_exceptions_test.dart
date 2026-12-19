import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/core/errors/network_exceptions.dart';

void main() {
  group('NetworkExceptions.fromResponse', () {
    test('validation errors with list values', () {
      final e = NetworkExceptions.fromResponse(
        400,
        '{"non_field_errors": ["Invalid OTP."]}',
      );
      expect(e.message, 'Invalid OTP.');
      expect(e.fieldErrors['non_field_errors'], 'Invalid OTP.');
    });

    test('validation errors with plain string values', () {
      final e = NetworkExceptions.fromResponse(
        400,
        '{"phone_number": "This contact already exists."}',
      );
      expect(e.message, 'This contact already exists.');
      expect(e.hasField('phone_number'), isTrue);
    });

    test('generic field messages are prefixed with the field name', () {
      final e = NetworkExceptions.fromResponse(
        400,
        '{"email": ["Enter a valid email address."]}',
      );
      expect(e.message, 'Email: Enter a valid email address.');
    });

    test('detail and SimpleJWT bodies', () {
      final e = NetworkExceptions.fromResponse(
        401,
        '{"detail": "Given token not valid for any token type", "code": "token_not_valid", "messages": []}',
      );
      expect(e.isUnauthorized, isTrue);
      expect(e.code, 'token_not_valid');
      expect(e.message, 'Given token not valid for any token type');
    });

    test('business setup wrapper with nested detail', () {
      final e = NetworkExceptions.fromResponse(
        400,
        '{"success": false, "detail": {"non_field_errors": "Business profile already exists."}}',
      );
      expect(e.message, 'Business profile already exists.');
    });

    test('Sent.dm provider errors prefer the hint', () {
      final e = NetworkExceptions.fromResponse(
        422,
        '{"success": false, "message": "Unprocessable", "request_id": "r1", "hint": "Sent.dm rejected the request."}',
      );
      expect(e.message, 'Sent.dm rejected the request.');
    });

    test('readiness messages are exposed as field errors', () {
      final e = NetworkExceptions.fromResponse(
        400,
        '{"detail": "Business compliance profile is not ready.", "missing_fields": ["sentdm_tax_id"], "messages": {"sentdm_tax_id": "Tax ID is required."}}',
      );
      expect(e.message, 'Business compliance profile is not ready.');
      expect(e.fieldErrors['sentdm_tax_id'], 'Tax ID is required.');
    });

    test('HTML 500 falls back to a friendly message', () {
      final e = NetworkExceptions.fromResponse(500, '<html>Server Error</html>');
      expect(e.message, contains('Something went wrong'));
      expect(e.body, isNull);
    });
  });

  group('billing errors', () {
    test('402 insufficient_credits keeps the backend message', () {
      final e = NetworkExceptions.fromResponse(
        402,
        '{"success": false, "code": "insufficient_credits", "message": "Out of credits. Top up.", "data": {"required": 2}}',
      );
      expect(e.isPaymentRequired, isTrue);
      expect(e.isInsufficientCredits, isTrue);
      expect(e.message, 'Out of credits. Top up.');
      expect(e.fieldErrors, isEmpty);
    });

    test('402 without a body falls back', () {
      final e = NetworkExceptions.fromResponse(402, '');
      expect(e.message, "You're out of credits.");
    });

    test('403 subscription_required keeps the backend message', () {
      final e = NetworkExceptions.fromResponse(
        403,
        '{"success": false, "code": "subscription_required", "message": "Messaging needs an active Chesera Pro plan."}',
      );
      expect(e.isSubscriptionRequired, isTrue);
      expect(e.isForbidden, isTrue);
      expect(e.message, 'Messaging needs an active Chesera Pro plan.');
    });

    test('403 setup_fee_required and 503 store_unavailable', () {
      expect(
        NetworkExceptions.fromResponse(403, '{"code": "setup_fee_required", "message": "x", "success": false}')
            .isSetupFeeRequired,
        isTrue,
      );
      expect(NetworkExceptions.fromResponse(503, '').isStoreUnavailable, isTrue);
    });
  });
}
