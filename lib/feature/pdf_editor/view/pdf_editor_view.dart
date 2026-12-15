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
                            final scale = baseWidth / controller.pageWidth.value;
                            final left = line.bounds.left * scale;
                            final top = line.bounds.top * scale;
                            final boxWidth = line.bounds.width * scale;
                            final boxHeight = line.bounds.height * scale;
                            final padX = boxHeight * 0.10;
                            final padY = boxHeight * 0.06;
                            final text = controller.replacements[line.id] ?? '';

                            final maxWidth = math.max(
                              boxWidth,
                              math.min(line.maxReplacementWidth * scale, baseWidth - left),
                            );

                            TextStyle styleFor(double size, {bool outline = false}) => TextStyle(
                              inherit: false, // ignore the app theme's text style
                              textBaseline: TextBaseline.alphabetic,
                              color: outline ? null : line.color,
                              foreground: outline
                                  ? (Paint()
                                    ..color = line.color
                                    ..style = PaintingStyle.stroke
                                    ..strokeWidth = math.max(0.35, size * 0.025))
                                  : null,
                              fontSize: size,
                              fontFamily: line.displayFontFamily,
                              fontFamilyFallback: line.fontFamilyFallback,
                              fontWeight: line.isBold ? FontWeight.bold : FontWeight.normal,
                              fontStyle: line.isItalic ? FontStyle.italic : FontStyle.normal,
                              height: 1.0,
                            );

                            // Same size as the original; shrink only if the new text doesn't fit.
                            var fontSize = line.fontSize * scale;
                            final painter = TextPainter(
                              text: TextSpan(text: text, style: styleFor(fontSize)),
                              textDirection: TextDirection.ltr,
                              maxLines: 1,
                            )..layout();
                            var textWidth = painter.width;
                            painter.dispose();
                            if (textWidth > maxWidth) {
                              fontSize *= maxWidth / textWidth;
                              textWidth = maxWidth;
                            }

                            return Positioned(
                              left: left - padX,
                              top: top - padY,
                              width: math.max(boxWidth, textWidth) + padX * 2,
                              height: boxHeight + padY * 2,
                              child: IgnorePointer(
                                child: ColoredBox(
                                  color: line.backgroundColor,
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(horizontal: padX, vertical: padY),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          if (!line.isBold)
                                            Text(
                                              text,
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.visible,
                                              textScaler: TextScaler.noScaling,
                                              style: styleFor(fontSize, outline: true).copyWith(
                                                decoration: TextDecoration.none,
                                              ),
                                            ),
                                          Text(
                                            text,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.visible,
                                            textScaler: TextScaler.noScaling,
                                            style: styleFor(fontSize).copyWith(
                                              decoration: line.isUnderlined
                                                  ? TextDecoration.underline
                                                  : TextDecoration.none,
                                              decorationColor: line.color,
                                            ),
                                          ),
                                        ],
                                      ),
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
                                child: Obx(() => DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: Colors.blue,
                                      width: 1.5 / controller.zoom.value,
                                    ),
                                  ),
                                )),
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
