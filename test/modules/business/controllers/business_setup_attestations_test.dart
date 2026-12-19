import 'package:flutter_test/flutter_test.dart';
import 'package:remyza/modules/business/controllers/business_setup_controller.dart';

String labelFor(Map<String, String> codes, String code) =>
    codes.entries.firstWhere((e) => e.value == code).key;

void main() {
  BusinessSetupController setup({
    required String method,
    required String useCase,
  }) {
    final c = BusinessSetupController();
    c.field('optInMethod').text = labelFor(
      BusinessSetupController.optInMethods,
      method,
    );
    c.field('usUseCase').text = labelFor(
      BusinessSetupController.usUseCases,
      useCase,
    );
    return c;
  }

  test(
    'customer care via web form does not require the marketing attestation',
    () {
      expect(
        setup(method: 'web', useCase: 'CUSTOMER_CARE').requiredAttestations,
        ['privacy', 'optional', 'unchecked'],
      );
    },
  );

  test('marketing use case requires the marketing attestation', () {
    expect(
      setup(method: 'web', useCase: 'MARKETING').requiredAttestations,
      contains('disclosed'),
    );
  });

  test('text-message opt-in only requires the privacy attestation', () {
    expect(
      setup(
        method: 'subscriber_initiated',
        useCase: 'ACCOUNT_NOTIFICATION',
      ).requiredAttestations,
      ['privacy'],
    );
  });
}
