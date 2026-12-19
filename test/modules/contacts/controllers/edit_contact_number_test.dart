import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/modules/contacts/controllers/edit_contact_controller.dart';

void main() {
  test('the dial code shown in the picker is not repeated in the number', () {
    expect(
      EditContactController.nationalNumber('+15555550201', '+1'),
      '5555550201',
    );
  });

  test('a number from another country is kept whole', () {
    expect(
      EditContactController.nationalNumber('+447700900123', '+1'),
      '+447700900123',
    );
    expect(
      EditContactController.nationalNumber('5555550201', '+1'),
      '5555550201',
    );
  });
}
