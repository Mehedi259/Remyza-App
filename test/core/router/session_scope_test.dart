import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:remyza/core/router/session_scope.dart';
import 'package:remyza/core/services/session_service.dart';
import 'package:remyza/modules/shell/controllers/shell_controller.dart';

import '../../mocks/mock_auth_repository.dart';
import '../../mocks/mock_settings_repository.dart';
import '../../mocks/mock_storage_service.dart';

void main() {
  late SessionService session;

  setUp(() {
    Get.testMode = true;
    final storage = MockStorageService();
    session = Get.put(
      SessionService(
        storage,
        MockAuthRepository(storage),
        MockSettingsRepository(),
      ),
    );
  });

  tearDown(Get.reset);

  test('a new session starts with fresh screen controllers', () {
    SessionScope.ensureFresh();
    Get.put(ShellController()).selectedIndex.value = 4;

    // Same session: the controller (and its selected tab) is kept.
    SessionScope.ensureFresh();
    expect(Get.find<ShellController>().selectedIndex.value, 4);

    // After logout the next shell gets a new controller on the Home tab.
    session.onSessionEnded();
    SessionScope.ensureFresh();
    expect(Get.isRegistered<ShellController>(), isFalse);
    expect(Get.put(ShellController()).selectedIndex.value, 0);
  });
}
