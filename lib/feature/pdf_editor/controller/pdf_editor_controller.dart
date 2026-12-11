import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:any_docs/feature/pdf_editor/view/replace_text_dialog.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as image_codec;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:syncfusion_flutter_pdf/pdf.dart';

class PdfTextLine {
  const PdfTextLine({
    required this.id,
    required this.pageIndex,
    required this.text,
    required this.bounds,
    required this.fontSize,
    required this.fontName,
    this.color = Colors.black,
  });

  final String id;
  final int pageIndex;
  final String text;
  final Rect bounds;
  final double fontSize;
  final String fontName;
  final Color color;

  /// Maps PDF's standard font names to Flutter's closest built-in families.
  /// Embedded/custom PDF fonts cannot be reproduced unless their font files
  /// are bundled with the app.
  String get displayFontFamily {
    final name = fontName.toLowerCase();
    if (name.contains('courier') || name.contains('mono')) return 'monospace';
    if (name.contains('times') || name.contains('serif')) return 'serif';
    return 'Arial';
  }
}

class PdfEditorController extends GetxController {
  late final String filePath;
  late final String fileName;

  final pageIndex = 0.obs;
  final pageCount = 0.obs;
  final pageWidth = 1.0.obs;
  final pageHeight = 1.0.obs;
  final pageImage = Rxn<Uint8List>();
  final currentLines = <PdfTextLine>[].obs;
  final replacements = <String, String>{}.obs;
  final selectedId = RxnString();
  final isLoading = true.obs;
  final isExporting = false.obs;
  final historyVersion = 0.obs;
  final zoom = 1.0.obs;

  final List<Map<String, String>> _undo = [];
  final List<Map<String, String>> _redo = [];
  PdfDocument? _textDocument;
  pdfx.PdfDocument? _renderDocument;
  int _renderTicket = 0;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  List<PdfTextLine> get pageReplacements => currentLines
      .where((line) => replacements.containsKey(line.id))
      .toList(growable: false);
  PdfTextLine? get selectedLine => currentLines.firstWhereOrNull(
        (line) => line.id == selectedId.value,
      );

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is List && args.length >= 2) {
      filePath = args[0] as String;
      fileName = args[1] as String;
      _loadPage(0);
    } else {
      isLoading.value = false;
      Get.snackbar('PDF not selected', 'Choose a PDF file to edit.');
    }
  }

  Future<void> _loadPage(int index) async {
    final ticket = ++_renderTicket;
    isLoading.value = true;
    try {
      if (_textDocument == null) {
        _textDocument =
            PdfDocument(inputBytes: await File(filePath).readAsBytes());
        _renderDocument = await pdfx.PdfDocument.openFile(filePath);
        pageCount.value = _textDocument!.pages.count;
      }
      if (ticket != _renderTicket) return;
      pageIndex.value =
          index.clamp(0, math.max(0, pageCount.value - 1)).toInt();

      final page = _textDocument!.pages[pageIndex.value];
      pageWidth.value = page.size.width;
      pageHeight.value = page.size.height;
      final lines = PdfTextExtractor(_textDocument!).extractTextLines(
        startPageIndex: pageIndex.value,
        endPageIndex: pageIndex.value,
      );
      final renderPage = await _renderDocument!.getPage(pageIndex.value + 1);
      final ratio = renderPage.height / renderPage.width;
      final render = await renderPage.render(
        width: 1400,
        height: 1400 * ratio,
        format: pdfx.PdfPageImageFormat.png,
      );
      await renderPage.close();
      if (ticket == _renderTicket && render?.bytes != null) {
        final colors = await _sampleTextColors(
          render!.bytes,
          lines.map((line) => line.bounds).toList(growable: false),
          page.size,
        );
        currentLines.assignAll(List.generate(lines.length, (i) {
          final line = lines[i];
          return PdfTextLine(
            id: '${pageIndex.value}:$i',
            pageIndex: pageIndex.value,
            text: line.text,
            bounds: line.bounds,
            fontSize: line.fontSize,
            fontName: line.fontName,
            color: colors[i],
          );
        }));
        pageImage.value = render!.bytes;
      }
    } catch (error, stackTrace) {
      debugPrint('PDF text editor page load error: $error');
      debugPrintStack(stackTrace: stackTrace);
      Get.snackbar('Could not open PDF text', error.toString());
    } finally {
      if (ticket == _renderTicket) isLoading.value = false;
    }
  }

  Future<void> goToPage(int index) async {
    if (index >= 0 && index < pageCount.value && index != pageIndex.value) {
      selectedId.value = null;
      await _loadPage(index);
    }
  }

  void selectTextAt(Offset position, Size canvasSize) {
    PdfTextLine? closestLine;
    var closestDistance = double.infinity;
    for (final line in currentLines) {
      final bounds = Rect.fromLTWH(
        line.bounds.left / pageWidth.value * canvasSize.width,
        line.bounds.top / pageHeight.value * canvasSize.height,
        line.bounds.width / pageWidth.value * canvasSize.width,
        line.bounds.height / pageHeight.value * canvasSize.height,
      );
      final expandedBounds = bounds.inflate(18);
      if (!expandedBounds.contains(position)) continue;
      final center = bounds.center;
      final distance = (center - position).distanceSquared;
      if (distance < closestDistance) {
        closestDistance = distance;
        closestLine = line;
      }
    }
    selectedId.value = closestLine?.id;
    if (closestLine != null) {
      editText(closestLine);
    }
  }

  Future<void> editSelectedText() async {
    final id = selectedId.value;
    if (id == null) return;
    final line =
        currentLines.firstWhereOrNull((candidate) => candidate.id == id);
    if (line != null) await editText(line);
  }

  Future<void> editText(PdfTextLine line) async {
    try {
      final editedText = await Get.dialog<String>(ReplaceTextDialog(
        initialText: replacements[line.id] ?? line.text,
      ));
      if (editedText == null || editedText == (replacements[line.id] ?? line.text)) {
        return;
      }
      _recordHistory();
      replacements[line.id] = editedText;
      replacements.refresh();
      currentLines.refresh();
      pageImage.refresh();
    } catch (error, stackTrace) {
      debugPrint('PDF text replacement dialog error: $error');
      debugPrintStack(stackTrace: stackTrace);
      Get.snackbar('Could not replace text', error.toString());
    }
  }

  void _recordHistory() {
    _undo.add(Map<String, String>.from(replacements));
    _redo.clear();
    historyVersion.value++;
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(Map<String, String>.from(replacements));
    replacements.assignAll(_undo.removeLast());
    historyVersion.value++;
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(Map<String, String>.from(replacements));
    replacements.assignAll(_redo.removeLast());
    historyVersion.value++;
  }

  void setZoom(double value) {
    zoom.value = value.clamp(.5, 3.0);
    zoom.refresh();
  }

  Future<void> export() async {
    if (replacements.isEmpty) {
      Get.snackbar('No replacements', 'Tap text on the page to replace it.');
      return;
    }
    final confirmed = await Get.dialog<bool>(AlertDialog(
      title: const Text('Export edited copy'),
      content: const Text(
        'To replace text without a paid editor, every page will be flattened to an image. The original PDF stays unchanged, but the exported copy will not have selectable or searchable text.',
      ),
      actions: [
        TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Get.back(result: true),
            child: const Text('Continue')),
      ],
    ));
    if (confirmed != true) return;

    isExporting.value = true;
    final output = pw.Document();
    try {
      final source = _textDocument!;
      final renderer = _renderDocument!;
      for (var pageIndex = 0; pageIndex < pageCount.value; pageIndex++) {
        final sourcePage = source.pages[pageIndex];
        final renderPage = await renderer.getPage(pageIndex + 1);
        final pageWidthPx =
            math.min(1800.0, sourcePage.size.width * 2).toDouble();
        final pageHeightPx =
            pageWidthPx * sourcePage.size.height / sourcePage.size.width;
        final rendered = await renderPage.render(
          width: pageWidthPx,
          height: pageHeightPx,
          format: pdfx.PdfPageImageFormat.jpeg,
          backgroundColor: '#ffffff',
          quality: 90,
        );
        await renderPage.close();
        if (rendered == null) {
          throw StateError('Could not render page ${pageIndex + 1}.');
        }

        final changedLines = replacements.entries
            .where((entry) => entry.key.startsWith('$pageIndex:'))
            .toList(growable: false);
        final textLines = PdfTextExtractor(source).extractTextLines(
          startPageIndex: pageIndex,
          endPageIndex: pageIndex,
        );
        final lineColors = await _sampleTextColors(
          rendered.bytes,
          textLines.map((line) => line.bounds).toList(growable: false),
          sourcePage.size,
        );
        final edits = <PdfTextLine>[];
        final replacementByLineIndex = <int, String>{};
        for (final entry in changedLines) {
          final lineIndex = int.tryParse(entry.key.split(':').last);
          if (lineIndex == null || lineIndex >= textLines.length) continue;
          final line = textLines[lineIndex];
          replacementByLineIndex[lineIndex] = entry.value;
          edits.add(PdfTextLine(
            id: entry.key,
            pageIndex: pageIndex,
            text: entry.value,
            bounds: line.bounds,
            fontSize: line.fontSize,
            fontName: line.fontName,
            color: lineColors[lineIndex],
          ));
        }

        final imageBytes = edits.isEmpty
            ? rendered.bytes
            : await _paintReplacements(rendered.bytes, edits, sourcePage.size);
        output.addPage(pw.Page(
          pageFormat:
              pdf.PdfPageFormat(sourcePage.size.width, sourcePage.size.height),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            children: [
              pw.Positioned.fill(
                child:
                    pw.Image(pw.MemoryImage(imageBytes), fit: pw.BoxFit.fill),
              ),
              for (var lineIndex = 0; lineIndex < textLines.length; lineIndex++)
                _hiddenTextLayer(
                  textLines[lineIndex],
                  replacementByLineIndex[lineIndex] ??
                      textLines[lineIndex].text,
                ),
            ],
          ),
        ));
      }

      final bytes = Uint8List.fromList(await output.save());
      final directory = await getApplicationDocumentsDirectory();
      final baseName =
          fileName.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      final outputFile = File(
        '${directory.path}/${baseName}_edited_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await outputFile.writeAsBytes(bytes, flush: true);
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Save edited PDF',
        fileName: outputFile.uri.pathSegments.last,
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );
      Get.snackbar(
        'PDF exported',
        savedPath == null
            ? 'A copy was created in app documents.'
            : 'Edited copy saved successfully.',
      );
    } catch (error, stackTrace) {
      debugPrint('PDF text replacement export error: $error');
      debugPrintStack(stackTrace: stackTrace);
      Get.snackbar('Export failed', error.toString());
    } finally {
      isExporting.value = false;
    }
  }

  pw.Widget _hiddenTextLayer(TextLine line, String text) {
    return pw.Positioned(
      left: line.bounds.left,
      top: line.bounds.top,
      child: pw.SizedBox(
        width: line.bounds.width,
        height: line.bounds.height,
        child: pw.Opacity(
          opacity: 0,
          child: pw.Text(
            text,
            softWrap: false,
            style:
                pw.TextStyle(fontSize: math.max(1, line.fontSize).toDouble()),
          ),
        ),
      ),
    );
  }

  Future<List<Color>> _sampleTextColors(
    Uint8List imageBytes,
    List<Rect> bounds,
    Size pageSize,
  ) async {
    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final rendered = frame.image;
    final rgba = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (rgba == null) {
      rendered.dispose();
      codec.dispose();
      return List<Color>.filled(bounds.length, Colors.black);
    }

    final scaleX = rendered.width / pageSize.width;
    final scaleY = rendered.height / pageSize.height;
    final colors = <Color>[];
    for (final boundsRect in bounds) {
      final left = (boundsRect.left * scaleX)
          .floor()
          .clamp(0, rendered.width - 1)
          .toInt();
      final top = (boundsRect.top * scaleY)
          .floor()
          .clamp(0, rendered.height - 1)
          .toInt();
      final right = (boundsRect.right * scaleX)
          .ceil()
          .clamp(left + 1, rendered.width)
          .toInt();
      final bottom = (boundsRect.bottom * scaleY)
          .ceil()
          .clamp(top + 1, rendered.height)
          .toInt();
      var darkest = 766;
      var darkRed = 0;
      var darkGreen = 0;
      var darkBlue = 0;
      var darkSamples = 0;
      var chromaRed = 0;
      var chromaGreen = 0;
      var chromaBlue = 0;
      var chromaSamples = 0;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final offset = (y * rendered.width + x) * 4;
          final r = rgba.getUint8(offset);
          final g = rgba.getUint8(offset + 1);
          final b = rgba.getUint8(offset + 2);
          final luminance = r + g + b;
          final chroma = (math.max(r, math.max(g, b)) -
                  math.min(r, math.min(g, b)))
              .toInt();
          // Prefer saturated pixels when the source text is colored. The
          // darkest-pixel method alone mistakes nearby black text for color.
          if (chroma > 35 && luminance < 735) {
            final weight = chroma - 35;
            chromaRed += r * weight;
            chromaGreen += g * weight;
            chromaBlue += b * weight;
            chromaSamples += weight;
          }
          if (luminance < darkest) {
            darkest = luminance;
            darkRed = r;
            darkGreen = g;
            darkBlue = b;
            darkSamples = 1;
          } else if (luminance <= darkest + 18) {
            darkRed += r;
            darkGreen += g;
            darkBlue += b;
            darkSamples++;
          }
        }
      }
      if (chromaSamples > 0) {
        colors.add(Color.fromARGB(
          255,
          chromaRed ~/ chromaSamples,
          chromaGreen ~/ chromaSamples,
          chromaBlue ~/ chromaSamples,
        ));
      } else {
        colors.add(darkSamples == 0
            ? Colors.black
            : Color.fromARGB(
                255,
                darkRed ~/ darkSamples,
                darkGreen ~/ darkSamples,
                darkBlue ~/ darkSamples,
              ));
      }
    }
    rendered.dispose();
    codec.dispose();
    return colors;
  }

  Future<Uint8List> _paintReplacements(
    Uint8List sourceBytes,
    List<PdfTextLine> edits,
    Size pageSize,
  ) async {
    final codec = await ui.instantiateImageCodec(sourceBytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final scaleX = image.width / pageSize.width;
    final scaleY = image.height / pageSize.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());

    for (final edit in edits) {
      final bounds = edit.bounds;
      final left = bounds.left * scaleX;
      final top = bounds.top * scaleY;
      final width = math.max(2.0, bounds.width * scaleX).toDouble();
      final height = math.max(2.0, bounds.height * scaleY).toDouble();
      // The extracted text bounds can be a little tighter than the glyphs
      // painted by the PDF renderer. Extend the white patch to fully hide the
      // original glyph edges before drawing the replacement.
      final horizontalPadding = math.max(2.0, height * .12).toDouble();
      final verticalPadding = math.max(2.0, height * .08).toDouble();
      canvas.drawRect(
        Rect.fromLTRB(
          left - horizontalPadding,
          top - verticalPadding,
          left + width + horizontalPadding,
          top + height + verticalPadding,
        ),
        Paint()..color = Colors.white,
      );
      var replacementFontSize =
          math.max(6.0, edit.fontSize * scaleY).toDouble();
      late TextPainter painter;
      for (var attempt = 0; attempt < 40; attempt++) {
        painter = TextPainter(
          text: TextSpan(
            text: edit.text,
            style: TextStyle(
              color: edit.color,
              fontSize: replacementFontSize,
              fontFamily: edit.displayFontFamily,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: width);
        if (!painter.didExceedMaxLines && painter.height <= height) break;
        replacementFontSize *= .9;
      }
      painter.paint(canvas, Offset(left, top));
    }

    final picture = recorder.endRecording();
    final resultImage = await picture.toImage(image.width, image.height);
    final data = await resultImage.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    codec.dispose();
    picture.dispose();
    resultImage.dispose();
    if (data == null) {
      throw StateError('Could not encode the edited page.');
    }
    final rgbaPage = image_codec.decodePng(data.buffer.asUint8List());
    if (rgbaPage == null) {
      throw StateError('Could not compress the edited page.');
    }
    return Uint8List.fromList(image_codec.encodeJpg(rgbaPage, quality: 90));
  }

  @override
  void onClose() {
    _renderTicket++;
    _textDocument?.dispose();
    _renderDocument?.close();
    super.onClose();
  }
}
