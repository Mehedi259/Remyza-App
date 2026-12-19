import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:remyza/modules/home/controllers/home_controller.dart';

import '../../../helpers/fake_data_factory.dart';
import '../../../helpers/widget_test_helper.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    registerFakeDependencies();
  });
  tearDown(Get.reset);

  test('recent activity shows the newest inbox conversations', () async {
    final controller = HomeController();
    await controller.refreshData();

    final expected = FakeData.conversations
        .take(HomeController.recentActivityLimit)
        .map((c) => c.id)
        .toList();
    expect(controller.recentActivity.map((c) => c.id).toList(), expected);
    expect(controller.recentActivityLoading.value, isFalse);
  });
}
