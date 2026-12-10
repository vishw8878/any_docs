import 'package:any_docs/feature/pdf_editor/controller/pdf_editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class PdfEditorView extends GetView<PdfEditorController> {
  const PdfEditorView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xfff1f3f6),
        appBar: AppBar(
          title: const Text('Edit existing text',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          actions: [
            Obx(() {
              controller.historyVersion.value;
              return IconButton(
                tooltip: 'Undo',
                onPressed: controller.canUndo ? controller.undo : null,
                icon: const Icon(Icons.undo),
              );
            }),
            Obx(() {
              controller.historyVersion.value;
              return IconButton(
                tooltip: 'Redo',
                onPressed: controller.canRedo ? controller.redo : null,
                icon: const Icon(Icons.redo),
              );
            }),
            Obx(() => IconButton(
                  tooltip: 'Export edited copy',
                  onPressed:
                      controller.isExporting.value ? null : controller.export,
                  icon: controller.isExporting.value
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.file_download_outlined),
                )),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              color: const Color(0xffe8efff),
              child: const Text(
                'Tap text on the page to replace it',
                style: TextStyle(fontSize: 13),
              ),
            ),
            Expanded(
              child: Obx(() {
                if (controller.isLoading.value) {
                  return const Center(child: CircularProgressIndicator());
                }
                final bytes = controller.pageImage.value;
                if (bytes == null) {
                  return const Center(
                      child: Text('Unable to display this page'));
                }
                return LayoutBuilder(builder: (context, constraints) {
                  final width = constraints.maxWidth - 24;
                  final height = width *
                      controller.pageHeight.value /
                      controller.pageWidth.value;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: width * controller.zoom.value,
                        height: height * controller.zoom.value,
                        child: Transform.scale(
                          scale: controller.zoom.value,
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: width,
                            height: height,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(bytes,
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.medium),
                                if (controller.currentLines.isEmpty)
                                  const Positioned(
                                    left: 20,
                                    right: 20,
                                    top: 24,
                                    child: IgnorePointer(
                                      child: Card(
                                        child: Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Text(
                                            'No selectable text was found on this page. Scanned pages need OCR before their text can be replaced.',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ...controller.pageReplacements.map((line) {
                                  final x = line.bounds.left /
                                      controller.pageWidth.value;
                                  final y = line.bounds.top /
                                      controller.pageHeight.value;
                                  final w = line.bounds.width /
                                      controller.pageWidth.value;
                                  final h = line.bounds.height /
                                      controller.pageHeight.value;
                                  return Positioned(
                                    left: x * width,
                                    top: y * height,
                                    width: w * width,
                                    height: h * height,
                                    child: Container(
                                      color: Colors.white,
                                      alignment: Alignment.topLeft,
                                      child: FittedBox(
                                        alignment: Alignment.topLeft,
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          controller.replacements[line.id] ??
                                              '',
                                          style: TextStyle(
                                            color: Colors.black,
                                            fontSize: mathMax(
                                                8,
                                                line.fontSize *
                                                    width /
                                                    controller.pageWidth.value),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapUp: (details) =>
                                        controller.selectTextAt(
                                      details.localPosition,
                                      Size(width, height),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                                if (controller.selectedLine case final line?)
                                  Positioned(
                                    left: line.bounds.left /
                                        controller.pageWidth.value *
                                        width,
                                    top: line.bounds.top /
                                        controller.pageHeight.value *
                                        height,
                                    width: line.bounds.width /
                                        controller.pageWidth.value *
                                        width,
                                    height: line.bounds.height /
                                        controller.pageHeight.value *
                                        height,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: Colors.blue,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                });
              }),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: const BoxDecoration(color: Colors.white, boxShadow: [
                BoxShadow(color: Color(0x18000000), blurRadius: 8)
              ]),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Obx(() => IconButton(
                          tooltip: 'Previous page',
                          onPressed: controller.pageIndex.value > 0
                              ? () => controller
                                  .goToPage(controller.pageIndex.value - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        )),
                    Expanded(
                      child: Center(
                        child: Obx(() => Text(
                              '${controller.pageIndex.value + 1} / ${controller.pageCount.value}  •  ${controller.currentLines.length} text lines',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            )),
                      ),
                    ),
                    Obx(() => IconButton(
                          tooltip: 'Edit selected text',
                          onPressed: controller.selectedId.value == null
                              ? null
                              : controller.editSelectedText,
                          icon: const Icon(Icons.edit_outlined),
                        )),
                    IconButton(
                      tooltip: 'Zoom out',
                      onPressed: () =>
                          controller.setZoom(controller.zoom.value - .25),
                      icon: const Icon(Icons.zoom_out),
                    ),
                    Obx(() => Text(
                          '${(controller.zoom.value * 100).round()}%',
                          style: const TextStyle(fontSize: 12),
                        )),
                    IconButton(
                      tooltip: 'Zoom in',
                      onPressed: () =>
                          controller.setZoom(controller.zoom.value + .25),
                      icon: const Icon(Icons.zoom_in),
                    ),
                    Obx(() => IconButton(
                          tooltip: 'Next page',
                          onPressed: controller.pageIndex.value + 1 <
                                  controller.pageCount.value
                              ? () => controller
                                  .goToPage(controller.pageIndex.value + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

double mathMax(num a, num b) => a > b ? a.toDouble() : b.toDouble();
