import 'dart:math' as math;

import 'package:any_docs/feature/pdf_editor/controller/pdf_editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class PdfEditorView extends GetView<PdfEditorController> {
  const PdfEditorView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() => PopScope<Object?>(
    canPop: controller.replacements.isEmpty || controller.allowExit.value,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && controller.replacements.isNotEmpty) {
        controller.confirmDiscardAndExit();
      }
    },
    child: Scaffold(
    backgroundColor: const Color(0xfff1f3f6),
    appBar: AppBar(
      title: const Text(
        'Edit existing text',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      actions: [
        Obx(() => IconButton(
          tooltip: 'Undo',
          onPressed: controller.canUndoObs.value
              ? controller.undo
              : null,
          icon: const Icon(Icons.undo),
        )),
        Obx(() => IconButton(
          tooltip: 'Redo',
          onPressed: controller.canRedoObs.value
              ? controller.redo
              : null,
          icon: const Icon(Icons.redo),
        )),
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
            'Tap a word on the page to replace it',
            style: TextStyle(fontSize: 13),
          ),
        ),
        Expanded(
          child: Obx(() {
            // Force Obx to subscribe to undo/redo and replacement edits
            controller.historyVersion.value;

            if (controller.isLoading.value) {
              return const Center(child: CircularProgressIndicator());
            }
            final bytes = controller.pageImage.value;
            if (bytes == null) {
              return const Center(
                child: Text('Unable to display this page'),
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {

                final baseWidth = math.max(1.0, constraints.maxWidth - 24);
                final baseHeight = baseWidth *
                    controller.pageHeight.value /
                    controller.pageWidth.value;

                return InteractiveViewer(
                  transformationController:
                  controller.transformationController,
                  minScale: PdfEditorController.minZoom,
                  maxScale: PdfEditorController.maxZoom,
                  boundaryMargin: const EdgeInsets.all(80),
                  constrained: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 16,
                    ),
                    child: SizedBox(
                      width: baseWidth,
                      height: baseHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Image.memory(
                              bytes,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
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

                            final boxLeft = x * baseWidth;
                            final boxTop = y * baseHeight;
                            final boxWidth = w * baseWidth;
                            final boxHeight = h * baseHeight;
                            // Extra horizontal cover hides trailing glyph overhangs
                            final coverX = math.max(1.5, boxHeight * 0.10);
                            final coverY = math.max(2.0, boxHeight * 0.10);

                            final maxAllowedWidth = math.max(
                              boxWidth,
                              math.min(
                                line.maxReplacementWidth /
                                    controller.pageWidth.value *
                                    baseWidth,
                                (baseWidth - boxLeft) - 8,
                              ),
                            );
                            final replacementText =
                                controller.replacements[line.id] ?? '';
                            final isAllCapsHeading = replacementText.length > 2 &&
                                replacementText == replacementText.toUpperCase() &&
                                replacementText != replacementText.toLowerCase();
                            // Match visual glyph height to the extracted line bounds
                            var calibratedFontSize = math.max(
                              6.0,
                              math.min(
                                line.fontSize * baseWidth / controller.pageWidth.value,
                                boxHeight * 0.92,
                              ),
                            );
                            TextStyle replacementStyle() => TextStyle(
                                  color: line.color,
                                  fontSize: calibratedFontSize,
                                  fontFamily: line.displayFontFamily,
                                  fontFamilyFallback: line.fontFamilyFallback,
                                  fontWeight: line.isBold
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  fontStyle: line.isItalic
                                      ? FontStyle.italic
                                      : FontStyle.normal,
                                  letterSpacing:
                                      isAllCapsHeading ? 0.8 : null,
                                  height: 1.0,
                                );

                            late TextPainter replacementPainter;
                            for (var attempt = 0; attempt < 25; attempt++) {
                              replacementPainter = TextPainter(
                                text: TextSpan(
                                  text: replacementText,
                                  style: replacementStyle(),
                                ),
                                textDirection: TextDirection.ltr,
                                maxLines: 1,
                              )..layout();
                              if (replacementPainter.width <=
                                  maxAllowedWidth) {
                                break;
                              }
                              calibratedFontSize *= 0.94;
                            }
                            final coverWidth = math.max(
                              boxWidth,
                              math.min(
                                replacementPainter.width,
                                maxAllowedWidth,
                              ),
                            );
                            return Positioned(
                              left: boxLeft - coverX,
                              top: boxTop - coverY,
                              width: maxAllowedWidth + coverX * 2,
                              height: boxHeight + coverY * 2,
                              child: IgnorePointer(
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      left: 0,
                                      top: 0,
                                      width: coverWidth + coverX * 2,
                                      height: boxHeight + coverY * 2,
                                      child: ColoredBox(
                                        color: line.backgroundColor,
                                      ),
                                    ),
                                    Positioned(
                                      left: coverX,
                                      top: coverY,
                                      width: maxAllowedWidth,
                                      height: boxHeight,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Text(
                                            replacementText,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.visible,
                                            style: replacementStyle(),
                                          ),
                                          if (line.isUnderlined)
                                            Positioned(
                                              left: 0,
                                              top: boxHeight + 1,
                                              width: boxWidth,
                                              child: Container(
                                                height: math.max(
                                                  0.7,
                                                  boxHeight * 0.035,
                                                ),
                                                color: line.color,
                                              ),
                                            ),
                                        ],
                                        ),
                                      ),
                                    ),
                                  ],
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
                                    Size(baseWidth, baseHeight),
                                  ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                          if (controller.selectedWord case final line?)
                            Positioned(
                              left: line.bounds.left /
                                  controller.pageWidth.value *
                                  baseWidth,
                              top: line.bounds.top /
                                  controller.pageHeight.value *
                                  baseHeight,
                              width: line.bounds.width /
                                  controller.pageWidth.value *
                                  baseWidth,
                              height: line.bounds.height /
                                  controller.pageHeight.value *
                                  baseHeight,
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
                );
              },
            );
          }),
        ),  Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(color: Color(0x18000000), blurRadius: 8),
            ],
          ),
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
                      '${controller.pageIndex.value + 1} / ${controller.pageCount.value}  •  ${controller.currentWords.length} words',
                      style:
                      const TextStyle(fontWeight: FontWeight.w600),
                    )),
                  ),
                ),
                Obx(() => IconButton(
                  tooltip: 'Edit selected word',
                  onPressed: controller.selectedId.value == null
                      ? null
                      : controller.editSelectedText,
                  icon: const Icon(Icons.edit_outlined),
                )),
                Obx(() => IconButton(
                  tooltip: 'Zoom out',
                  onPressed: controller.zoom.value >
                      PdfEditorController.minZoom
                      ? controller.zoomOut
                      : null,
                  icon: const Icon(Icons.zoom_out),
                )),
                Obx(() => GestureDetector(
                  onDoubleTap: controller.resetZoom,
                  child: Text(
                    '${(controller.zoom.value * 100).round()}%',
                    style: const TextStyle(fontSize: 12),
                  ),
                )),
                Obx(() => IconButton(
                  tooltip: 'Zoom in',
                  onPressed: controller.zoom.value <
                      PdfEditorController.maxZoom
                      ? controller.zoomIn
                      : null,
                  icon: const Icon(Icons.zoom_in),
                )),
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
  )));
}
