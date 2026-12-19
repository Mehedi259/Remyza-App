import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/core/utils/validators.dart';

void main() {
  group('Validators.toE164', () {
    test('combines dial code and local number', () {
      expect(Validators.toE164('+1', '555 012-3456'), '+15550123456');
    });

    test('drops a leading trunk zero', () {
      expect(Validators.toE164('+880', '01560123456'), '+8801560123456');
    });

    test('keeps numbers that already have a plus', () {
      expect(Validators.toE164('+44', '+1 (555) 234-5678'), '+15552345678');
    });
  });

  test('isE164', () {
    expect(Validators.isE164('+15552345678'), isTrue);
    expect(Validators.isE164('5552345678'), isFalse);
  });
}
