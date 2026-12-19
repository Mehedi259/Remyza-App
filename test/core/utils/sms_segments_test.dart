import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/core/utils/sms_segments.dart';

void main() {
  // Shared vectors from backend iap plan §7.2 — keep in sync with the server.
  final vectors = <(int, String, String, SmsSegments)>[
    (1, 'Hello', 'carrier', const SmsSegments('GSM-7', 5, 1)),
    (2, 'a' * 160, 'carrier', const SmsSegments('GSM-7', 160, 1)),
    (3, 'a' * 161, 'carrier', const SmsSegments('GSM-7', 161, 2)),
    (4, 'a' * 306, 'carrier', const SmsSegments('GSM-7', 306, 2)),
    (5, 'a' * 307, 'carrier', const SmsSegments('GSM-7', 307, 3)),
    (6, '€' * 80, 'carrier', const SmsSegments('GSM-7', 160, 1)),
    (7, '€' * 81, 'carrier', const SmsSegments('GSM-7', 162, 2)),
    (8, '😀', 'carrier', const SmsSegments('UCS-2', 2, 1)),
    (9, '😀' * 35, 'carrier', const SmsSegments('UCS-2', 70, 1)),
    (10, '😀' * 36, 'carrier', const SmsSegments('UCS-2', 72, 2)),
    (11, '${'a' * 69}ç', 'carrier', const SmsSegments('UCS-2', 70, 1)),
    (12, '${'a' * 70}ç', 'carrier', const SmsSegments('UCS-2', 71, 2)),
    (13, 'a' * 161, 'fixed_160', const SmsSegments('FIXED', 161, 2)),
  ];

  for (final (n, input, mode, expected) in vectors) {
    test('vector $n', () => expect(SmsSegments.count(input, mode: mode), expected));
  }

  test('empty text', () => expect(SmsSegments.count(''), const SmsSegments('GSM-7', 0, 0)));
}
