import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/modules/business/controllers/business_setup_controller.dart';

void main() {
  // A saved profile is shown again by looking its code up, so a code with
  // two labels would come back as the wrong choice.
  final maps = {
    'entityTypes': BusinessSetupController.entityTypes,
    'verticals': BusinessSetupController.verticals,
    'optInMethods': BusinessSetupController.optInMethods,
    'usUseCases': BusinessSetupController.usUseCases,
  };
  for (final entry in maps.entries) {
    test('${entry.key} gives each code one label', () {
      final codes = entry.value.values.toList();
      expect(codes.toSet().length, codes.length);
    });
  }
}
