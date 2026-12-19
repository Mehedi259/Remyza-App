import 'package:get/get.dart';
import '../../../../core/interfaces/i_leads_repository.dart';
import '../controllers/leads_list_controller.dart';

class LeadsBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<LeadsListController>(
      () => LeadsListController(Get.find<ILeadsRepository>()),
    );
  }
}
