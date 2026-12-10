import 'package:any_docs/feature/pdf_editor/controller/pdf_editor_controller.dart';
import 'package:get/get.dart';

class PdfEditorBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<PdfEditorController>(() => PdfEditorController());
  }
}
