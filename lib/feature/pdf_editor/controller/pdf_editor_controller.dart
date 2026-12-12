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


class PdfEditorController extends GetxController {
  late final String filePath;
  late final String fileName;

  final pageIndex = 0.obs;
  final pageCount = 0.obs;
  final pageWidth = 1.0.obs;
  final pageHeight = 1.0.obs;
  final pageImage = Rxn<Uint8List>();
  final currentWords = <PdfTextItem>[].obs;
  final replacements = <String, String>{}.obs;
  final selectedId = RxnString();
  final isLoading = true.obs;
  final isExporting = false.obs;
  final allowExit = false.obs;
  bool _exitConfirmationOpen = false;

  // Observable undo/redo state so Obx widgets rebuild reliably
  final canUndoObs = false.obs;
  final canRedoObs = false.obs;
  final historyVersion = 0.obs;

  // Zoom state synced with TransformationController for InteractiveViewer
  static const double minZoom = 0.5;
  static const double maxZoom = 3.0;
  static const double zoomStep = 0.25;
  final zoom = 1.0.obs;
  final TransformationController transformationController =
  TransformationController();

  final List _undo = [];
  final List _redo = [];
  PdfDocument? _textDocument;
  pdfx.PdfDocument? _renderDocument;
  int _renderTicket = 0;

  bool get canUndo => canUndoObs.value;
  bool get canRedo => canRedoObs.value;



  List<PdfTextItem> get pageReplacements => currentWords
      .where((word) => replacements.containsKey(word.id))
      .toList(growable: false);

  PdfTextItem? get selectedWord => currentWords.firstWhereOrNull(
        (line) => line.id == selectedId.value,
  );

  @override
  void onInit() {
    super.onInit();
    transformationController.addListener(_onTransformChanged);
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

  void _onTransformChanged() {
    final currentScale = transformationController.value.getMaxScaleOnAxis();
    if ((currentScale - zoom.value).abs() > 0.01) {
      zoom.value = currentScale.clamp(minZoom, maxZoom);
    }
  }

  void setZoom(double value) {
    final clamped = value.clamp(minZoom, maxZoom).toDouble();
    zoom.value = clamped;
    transformationController.value = Matrix4.identity()..scale(clamped);
  }

  void zoomIn() => setZoom(zoom.value + zoomStep);

  void zoomOut() => setZoom(zoom.value - zoomStep);

  void resetZoom() => setZoom(1.0);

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
        final words = _extractWords(lines);
        final boundsList = words
            .map((entry) => entry.word.bounds)
            .toList(growable: false);
        final styles = await _sampleLineAppearances(
          render!.bytes, // or rendered.bytes in export
          boundsList,
          page.size, // or sourcePage.size in export
        );
        currentWords.assignAll(List.generate(words.length, (i) {
          final entry = words[i];
          final word = entry.word;
          return PdfTextItem(
            id: '${pageIndex.value}:${entry.lineIndex}:${entry.wordIndex}',
            pageIndex: pageIndex.value,
            lineIndex: entry.lineIndex,
            wordIndex: entry.wordIndex,
            text: word.text,
            bounds: word.bounds,
            fontSize: entry.fontSize,
            fontName: entry.fontName,
            fontStyle: entry.fontStyle,
            maxReplacementWidth: entry.maxReplacementWidth,
            color: styles[i].color,
            backgroundColor: styles[i].backgroundColor,
            detectedBold: styles[i].isBold,
          );
        }));
        pageImage.value = render.bytes;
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
      resetZoom();
      await _loadPage(index);
    }
  }

  void selectTextAt(Offset position, Size canvasSize) {
    PdfTextItem? closestWord;
    var closestDistance = double.infinity;
    for (final word in currentWords) {
      final bounds = Rect.fromLTWH(
        word.bounds.left / pageWidth.value * canvasSize.width,
        word.bounds.top / pageHeight.value * canvasSize.height,
        word.bounds.width / pageWidth.value * canvasSize.width,
        word.bounds.height / pageHeight.value * canvasSize.height,
      );
      // Prefer the actual extracted line bounds. A large fixed expansion made
      // adjacent lines overlap, so taps on one line could select its neighbor.
      final dx = math.max(
        math.max(bounds.left - position.dx, 0.0),
        position.dx - bounds.right,
      ).toDouble();
      final dy = math.max(
        math.max(bounds.top - position.dy, 0.0),
        position.dy - bounds.bottom,
      ).toDouble();
      final distance = dx * dx + dy * dy;
      // Keep a small forgiving margin for thin glyph bounds while preventing
      // the hit regions of nearby lines from merging.
      if (distance > 16) continue;
      if (distance < closestDistance) {
        closestDistance = distance;
        closestWord = word;
      }
    }
    selectedId.value = closestWord?.id;
    if (closestWord != null) {
      editText(closestWord);
    }
  }

  Future<void> editSelectedText() async {
    final id = selectedId.value;
    if (id == null) return;
    final word =
    currentWords.firstWhereOrNull((candidate) => candidate.id == id);
    if (word != null) await editText(word);
  }

  Future<void> editText(PdfTextItem word) async {
    try {
      final currentValue = replacements[word.id] ?? word.text;
      final editedText = await Get.dialog<String>(ReplaceTextDialog(
        initialText: currentValue,
      ));
      if (editedText == null || editedText == currentValue) {
        return;
      }
      _recordHistory();
      if (editedText == word.text) {
        replacements.remove(word.id);
      } else {
        replacements[word.id] = editedText;
      }
      _notifyReplacementChange();
    } catch (error, stackTrace) {
      debugPrint('PDF text replacement dialog error: $error');
      debugPrintStack(stackTrace: stackTrace);
      Get.snackbar('Could not replace text', error.toString());
    }
  }

  Future<void> confirmDiscardAndExit() async {
    if (_exitConfirmationOpen || replacements.isEmpty || isClosed) return;
    _exitConfirmationOpen = true;
    final shouldDiscard = await Get.dialog<bool>(AlertDialog(
      title: const Text('Leave PDF editor?'),
      content: const Text(
        'Your changes in this editor will be discarded if you leave. The original PDF will stay unchanged.',
      ),
      actions: [
        TextButton(
          onPressed: () => Get.back(result: false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Get.back(result: true),
          child: const Text('OK'),
        ),
      ],
    ));
    _exitConfirmationOpen = false;

    if (shouldDiscard != true || isClosed) return;

    replacements.clear();
    selectedId.value = null;
    _notifyReplacementChange();
    allowExit.value = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isClosed) Get.back();
    });
  }

  void _syncHistoryFlags() {
    canUndoObs.value = _undo.isNotEmpty;
    canRedoObs.value = _redo.isNotEmpty;
    historyVersion.value++;
  }

  void _notifyReplacementChange() {
    replacements.refresh();
    currentWords.refresh();
  }

  void _recordHistory() {
    _undo.add(Map<String, String>.from(replacements));
    _redo.clear();
    _syncHistoryFlags();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(Map<String, String>.from(replacements));
    final previous = _undo.removeLast();
    replacements
      ..clear()
      ..addAll(previous);
    _syncHistoryFlags();
    _notifyReplacementChange();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(Map<String, String>.from(replacements));
    final next = _redo.removeLast();
    replacements
      ..clear()
      ..addAll(next);
    _syncHistoryFlags();
    _notifyReplacementChange();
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
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Get.back(result: true),
          child: const Text('Continue'),
        ),
      ],
    ));
    if (confirmed != true) return;

    isExporting.value = true;
    final output = pw.Document();
    try {
      final source = _textDocument!;
      final renderer = _renderDocument!;
      for (var pIndex = 0; pIndex < pageCount.value; pIndex++) {
        final sourcePage = source.pages[pIndex];
        final renderPage = await renderer.getPage(pIndex + 1);
        final pageWidthPx =
        math.min(1800.0, sourcePage.size.width * 2).toDouble();
        final pageHeightPx =
            pageWidthPx * sourcePage.size.height / sourcePage.size.width;

        // Render as lossless PNG so background/ink sampling matches preview
        final rendered = await renderPage.render(
          width: pageWidthPx,
          height: pageHeightPx,
          format: pdfx.PdfPageImageFormat.png,
          backgroundColor: '#ffffff',
        );
        await renderPage.close();
        if (rendered == null) {
          throw StateError('Could not render page ${pIndex + 1}.');
        }

        final changedWords = replacements.entries
            .where((entry) => entry.key.startsWith('$pIndex:'))
            .toList(growable: false);
        final textLines = PdfTextExtractor(source).extractTextLines(
          startPageIndex: pIndex,
          endPageIndex: pIndex,
        );
        final words = _extractWords(textLines);
        final boundsList =
            words.map((entry) => entry.word.bounds).toList(growable: false);

        final styles = await _sampleLineAppearances(
          rendered.bytes,
          boundsList,
          sourcePage.size,
        );

        final edits = <PdfTextItem>[];
        final replacementsByLine = <int, Map<int, String>>{};
        for (final entry in changedWords) {
          final idParts = entry.key.split(':');
          if (idParts.length != 3) continue;
          final lineIndex = int.tryParse(idParts[1]);
          final wordIndex = int.tryParse(idParts[2]);
          if (lineIndex == null ||
              wordIndex == null ||
              lineIndex < 0 ||
              lineIndex >= textLines.length ||
              wordIndex < 0) {
            continue;
          }
          final styleIndex = words.indexWhere(
            (item) =>
                item.lineIndex == lineIndex && item.wordIndex == wordIndex,
          );
          if (styleIndex < 0) continue;
          final wordRef = words[styleIndex];
          final word = wordRef.word;
          final style = styles[styleIndex];
          replacementsByLine
              .putIfAbsent(lineIndex, () => <int, String>{})[wordIndex] =
              entry.value;
          edits.add(PdfTextItem(
            id: entry.key,
            pageIndex: pIndex,
            lineIndex: lineIndex,
            wordIndex: wordIndex,
            text: entry.value,
            bounds: word.bounds,
            fontSize: wordRef.fontSize,
            fontName: wordRef.fontName,
            fontStyle: wordRef.fontStyle,
            color: style.color,
            backgroundColor: style.backgroundColor,
            detectedBold: style.isBold,
            maxReplacementWidth: wordRef.maxReplacementWidth,
          ));
        }

        final imageBytes = edits.isEmpty
            ? await _encodeJpeg(rendered.bytes)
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
                  _replaceWordsInLine(
                    textLines[lineIndex],
                    replacementsByLine[lineIndex] ?? const <int, String>{},
                  ),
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

  Future<Uint8List> _encodeJpeg(Uint8List pngBytes) async {
    final decoded = image_codec.decodePng(pngBytes);
    if (decoded == null) return pngBytes;
    return Uint8List.fromList(image_codec.encodeJpg(decoded, quality: 92));
  }

  Future<Uint8List> _paintReplacements(
      Uint8List sourceBytes,
      List<PdfTextItem> edits,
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
      final horizontalPadding = math.max(1.5, height * 0.10).toDouble();
      final verticalPadding = math.max(
        edit.isUnderlined ? height * 0.10 : 1.5,
        height * 0.06,
      ).toDouble();

      final isAllCapsHeading = edit.text.length > 2 &&
          edit.text == edit.text.toUpperCase() &&
          edit.text != edit.text.toLowerCase();

      var replacementFontSize = math.max(
        6.0,
        math.min(edit.fontSize * scaleY, height * 0.92),
      );
      final maxAllowedWidth = math.max(
        width,
        math.min(
          edit.maxReplacementWidth * scaleX,
          (image.width - left) - (8 * scaleX),
        ),
      );

      late TextPainter painter;
      for (var attempt = 0; attempt < 25; attempt++) {
        painter = TextPainter(
          text: TextSpan(
            text: edit.text,
            style: TextStyle(
              color: edit.color,
              fontSize: replacementFontSize,
              fontFamily: edit.displayFontFamily,
              fontFamilyFallback: edit.fontFamilyFallback,
              fontWeight: edit.isBold ? FontWeight.bold : FontWeight.normal,
              fontStyle: edit.isItalic ? FontStyle.italic : FontStyle.normal,
              letterSpacing: isAllCapsHeading ? 0.8 : null,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

        if (painter.width <= maxAllowedWidth) break;
        replacementFontSize *= 0.94;
      }

      // Cover the complete replacement word, including any width beyond the
      // original word bounds, so later letters cannot reveal the old fill.
      final coverWidth = math.max(width, painter.width).toDouble();
      canvas.drawRect(
        Rect.fromLTRB(
          left - horizontalPadding,
          top - verticalPadding,
          left + coverWidth + horizontalPadding,
          top + height + verticalPadding,
        ),
        Paint()..color = edit.backgroundColor,
      );

      final dy = top + (height - painter.height) / 2;
      painter.paint(canvas, Offset(left, dy));
      if (edit.isUnderlined) {
        final underlineY = top + height + 1;
        canvas.drawLine(
          Offset(left, underlineY),
          Offset(left + width, underlineY),
          Paint()
            ..color = edit.color
            ..strokeWidth = math.max(0.7, height * 0.035)
            ..strokeCap = StrokeCap.butt,
        );
      }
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
    return Uint8List.fromList(image_codec.encodeJpg(rgbaPage, quality: 92));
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

  String _replaceWordsInLine(TextLine line, Map<int, String> lineReplacements) {
    if (lineReplacements.isEmpty) return line.text;

    final output = StringBuffer();
    var cursor = 0;
    final words = line.wordCollection;
    for (var wordIndex = 0; wordIndex < words.length; wordIndex++) {
      final wordText = words[wordIndex].text;
      final wordStart = line.text.indexOf(wordText, cursor);
      if (wordStart < cursor) continue;
      output.write(line.text.substring(cursor, wordStart));
      output.write(lineReplacements[wordIndex] ?? wordText);
      cursor = wordStart + wordText.length;
    }
    output.write(line.text.substring(cursor));
    return output.toString();
  }



 /* Future<Uint8List> _paintReplacements(
      Uint8List sourceBytes,
      List<PdfTextItem> edits,
      Size pageSize,
      ) async
  {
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
      final horizontalPadding = math.max(2.0, height * .12).toDouble();
      final verticalPadding = math.max(2.0, height * .08).toDouble();

      canvas.drawRect(
        Rect.fromLTRB(
          left - horizontalPadding,
          top - verticalPadding,
          left + width + horizontalPadding,
          top + height + verticalPadding,
        ),
        Paint()..color = edit.backgroundColor,
      );

      var replacementFontSize =
      math.max(6.0, edit.fontSize * scaleY).toDouble();
      final maxAllowedWidth =
      math.max(width, (image.width - left) - (24 * scaleX));

      late TextPainter painter;
      for (var attempt = 0; attempt < 25; attempt++) {
        painter = TextPainter(
          text: TextSpan(
            text: edit.text,
            style: TextStyle(
              color: edit.color,
              fontSize: replacementFontSize,
              fontFamily: edit.displayFontFamily,
              fontFamilyFallback: edit.fontFamilyFallback,
              fontWeight: edit.isBold ? FontWeight.bold : FontWeight.normal,
              fontStyle: edit.isItalic ? FontStyle.italic : FontStyle.normal,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

        if (painter.width <= maxAllowedWidth) break;
        replacementFontSize *= 0.94;
      }

      final dy = top + (height - painter.height) / 2;
      painter.paint(canvas, Offset(left, dy));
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
  }*/

  @override
  void onClose() {
    _renderTicket++;
    transformationController.removeListener(_onTransformChanged);
    transformationController.dispose();
    _textDocument?.dispose();
    _renderDocument?.close();
    super.onClose();
  }


}

class PdfTextItem {
  const PdfTextItem({
    required this.id,
    required this.pageIndex,
    required this.lineIndex,
    required this.wordIndex,
    required this.text,
    required this.bounds,
    required this.fontSize,
    required this.fontName,
    required this.fontStyle,
    required this.maxReplacementWidth,
    this.color = Colors.black,
    this.backgroundColor = Colors.white,
    this.detectedBold,
  });

  final String id;
  final int pageIndex;
  final int lineIndex;
  final int wordIndex;
  final String text;
  final Rect bounds;
  final double fontSize;
  final String fontName;
  final List<PdfFontStyle> fontStyle;
  final double maxReplacementWidth;
  final Color color;
  final Color backgroundColor;
  final bool? detectedBold;

  String get displayFontFamily {
    final name = fontName.toLowerCase();
    if (name.contains('courier') ||
        name.contains('mono') ||
        name.contains('consola') ||
        name.contains('menlo')) {
      return 'monospace';
    }
    if (name.contains('times') ||
        name.contains('serif') ||
        name.contains('georgia') ||
        name.contains('garamond') ||
        name.contains('cambria') ||
        name.contains('palatino') ||
        name.contains('baskerville') ||
        name.contains('minion') ||
        name.contains('cidfont')) {
      return 'Noto Serif';
    }
    return 'Roboto';
  }

  List<String> get fontFamilyFallback {
    final name = fontName.toLowerCase();
    if (name.contains('mono') || name.contains('courier')) {
      return const ['Courier New', 'monospace'];
    }
    if (displayFontFamily == 'Noto Serif') {
      return const ['Times New Roman', 'Georgia', 'serif'];
    }
    return const ['Arial', 'Helvetica', 'sans-serif'];
  }

  bool get isBold {
    if (fontStyle.contains(PdfFontStyle.bold)) return true;
    final name = fontName.toLowerCase();
    if (name.contains('bold') ||
        name.contains('black') ||
        name.contains('heavy') ||
        name.contains('semibold') ||
        name.contains('demi')) {
      return true;
    }
    // The PDF extractor's regular flag can be inaccurate for embedded fonts;
    // let the rendered word's stroke weight override that fallback.
    if (detectedBold == true) return true;
    if (fontStyle.contains(PdfFontStyle.regular)) return false;
    if (name.contains('regular') || name.contains('light')) {
      return false;
    }
    return false;
  }

  bool get isItalic {
    final name = fontName.toLowerCase();
    return fontStyle.contains(PdfFontStyle.italic) ||
        name.contains('italic') ||
        name.contains('oblique');
  }

  bool get isUnderlined => fontStyle.contains(PdfFontStyle.underline);
}

class _WordReference {
  const _WordReference({
    required this.lineIndex,
    required this.wordIndex,
    required this.word,
    required this.maxReplacementWidth,
  });

  final int lineIndex;
  final int wordIndex;
  final TextWord word;
  final double maxReplacementWidth;

  TextGlyph? get _firstGlyph => word.glyphs.isEmpty ? null : word.glyphs.first;

  double get fontSize => _firstGlyph?.fontSize ?? word.fontSize;

  String get fontName => _firstGlyph?.fontName ?? word.fontName;

  List<PdfFontStyle> get fontStyle =>
      _firstGlyph?.fontStyle ?? word.fontStyle;
}

List<_WordReference> _extractWords(List<TextLine> lines) {
  final result = <_WordReference>[];
  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    final words = lines[lineIndex].wordCollection;
    for (var wordIndex = 0; wordIndex < words.length; wordIndex++) {
      final word = words[wordIndex];
      final width = math.max(1.0, word.bounds.width).toDouble();
      // Keep a replacement within the gap before the next word where possible.
      // The final word has no following word, so allow a modest expansion.
      final maxWidth = wordIndex + 1 < words.length
          ? math.max(
              width,
              words[wordIndex + 1].bounds.left - word.bounds.left - 1,
            ).toDouble()
          : width * 2.5;
      result.add(_WordReference(
        lineIndex: lineIndex,
        wordIndex: wordIndex,
        word: word,
        maxReplacementWidth: maxWidth,
      ));
    }
  }
  return result;
}

class _SampledLineStyle {
  const _SampledLineStyle({
    required this.color,
    required this.backgroundColor,
    required this.isBold,
  });

  final Color color;
  final Color backgroundColor;
  final bool isBold;
}

Future<List<_SampledLineStyle>> _sampleLineAppearances(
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
    return List<_SampledLineStyle>.filled(
      bounds.length,
      const _SampledLineStyle(
        color: Colors.black,
        backgroundColor: Colors.white,
        isBold: false,
      ),
    );
  }

  final sx = rendered.width / pageSize.width;
  final sy = rendered.height / pageSize.height;
  final results = <_SampledLineStyle>[];

  Color readPixel(int x, int y) {
    final cx = x.clamp(0, rendered.width - 1).toInt();
    final cy = y.clamp(0, rendered.height - 1).toInt();
    final offset = (cy * rendered.width + cx) * 4;
    final alpha = rgba.getUint8(offset + 3);
    final r = (rgba.getUint8(offset) * alpha + 255 * (255 - alpha)) ~/ 255;
    final g =
        (rgba.getUint8(offset + 1) * alpha + 255 * (255 - alpha)) ~/ 255;
    final b =
        (rgba.getUint8(offset + 2) * alpha + 255 * (255 - alpha)) ~/ 255;
    return Color.fromARGB(255, r, g, b);
  }

  // A report page often has one flat, pale gray surface while a word's
  // extracted bounds sit inside a white text band. Estimate the dominant page
  // fill from a sparse grid so that white bands don't become replacement fill.
  final pageColorBins = <int, List<int>>{};
  for (var y = 0; y < rendered.height; y += 8) {
    for (var x = 0; x < rendered.width; x += 8) {
      final color = readPixel(x, y);
      final key =
          ((color.red >> 3) << 10) | ((color.green >> 3) << 5) | (color.blue >> 3);
      final bucket =
          pageColorBins.putIfAbsent(key, () => <int>[0, 0, 0, 0]);
      bucket[0] += color.red;
      bucket[1] += color.green;
      bucket[2] += color.blue;
      bucket[3]++;
    }
  }
  final pageColorBucket = pageColorBins.values.reduce(
    (a, b) => b[3] > a[3] ? b : a,
  );
  final pageBackground = Color.fromARGB(
    255,
    pageColorBucket[0] ~/ pageColorBucket[3],
    pageColorBucket[1] ~/ pageColorBucket[3],
    pageColorBucket[2] ~/ pageColorBucket[3],
  );

  for (final rect in bounds) {
    final l = (rect.left * sx).floor().clamp(0, rendered.width - 1).toInt();
    final t = (rect.top * sy).floor().clamp(0, rendered.height - 1).toInt();
    final r = (rect.right * sx).ceil().clamp(l + 1, rendered.width).toInt();
    final b = (rect.bottom * sy).ceil().clamp(t + 1, rendered.height).toInt();

    // Sample well outside extracted word bounds. In report PDFs, the extractor
    // can include a white text band in the word bounds while the page itself
    // uses a pale gray fill. A shallow halo then samples the band and paints a
    // conspicuous white patch over the replacement.
    final padX = math.max(16, ((b - t) * 2.0).round());
    final padY = math.max(20, ((b - t) * 3.0).round());
    final bgBins = <int, List<int>>{};

    void addBgSample(int x, int y) {
      if (x < 0 || x >= rendered.width || y < 0 || y >= rendered.height) {
        return;
      }
      final c = readPixel(x, y);
      // The samples come from a ring outside the text bounds, so use the
      // dominant ring color even for dark page backgrounds. A luminance
      // cutoff here incorrectly turned gray or dark backgrounds white.
      final key = ((c.red >> 3) << 10) | ((c.green >> 3) << 5) | (c.blue >> 3);
      final bucket = bgBins.putIfAbsent(key, () => <int>[0, 0, 0, 0]);
      bucket[0] += c.red;
      bucket[1] += c.green;
      bucket[2] += c.blue;
      bucket[3]++;
    }

    // Use only pixels outside the line bounds so the old glyphs and any white
    // replacement cover do not bias the detected page background.
    for (var x = l - padX; x <= r + padX; x++) {
      addBgSample(x, t - padY);
      addBgSample(x, b + padY);
    }
    for (var y = t - padY; y <= b + padY; y++) {
      addBgSample(l - padX, y);
      addBgSample(r + padX, y);
    }

    Color bgColor = Colors.white;
    if (bgBins.isNotEmpty) {
      final dominantBg = bgBins.values.reduce(
            (a, b) => b[3] > a[3] ? b : a,
      );
      bgColor = Color.fromARGB(
        255,
        dominantBg[0] ~/ dominantBg[3],
        dominantBg[1] ~/ dominantBg[3],
        dominantBg[2] ~/ dominantBg[3],
      );
    }

    final localIsWhite =
        bgColor.red >= 245 && bgColor.green >= 245 && bgColor.blue >= 245;
    final pageSpread = math.max(
      pageBackground.red,
      math.max(pageBackground.green, pageBackground.blue),
    ) - math.min(
      pageBackground.red,
      math.min(pageBackground.green, pageBackground.blue),
    );
    final pageAverage =
        (pageBackground.red + pageBackground.green + pageBackground.blue) / 3;
    final pageIsPaleNeutral =
        pageSpread <= 18 && pageAverage >= 180 && pageAverage < 248;
    if (localIsWhite && pageIsPaleNeutral) {
      bgColor = pageBackground;
    }

    final bgLum = bgColor.red + bgColor.green + bgColor.blue;

    // 2. Sample text ink color & stroke density relative to actual background
    var totalPixels = 0;
    var inkPixels = 0;
    var heavyInkPixels = 0;
    var coloredInkPixels = 0;
    var darkest = 766;
    var darkRed = 0, darkGreen = 0, darkBlue = 0, darkSamples = 0;
    var chromaRed = 0, chromaGreen = 0, chromaBlue = 0, chromaSamples = 0;

    for (var y = t; y < b; y++) {
      for (var x = l; x < r; x++) {
        totalPixels++;
        final c = readPixel(x, y);
        final lum = c.red + c.green + c.blue;
        // Pixel must be noticeably darker than the local page background
        if (lum > bgLum - 55) continue;
        inkPixels++;
        if (lum < bgLum - 180) heavyInkPixels++;

        final chroma = (math.max(c.red, math.max(c.green, c.blue)) -
            math.min(c.red, math.min(c.green, c.blue)))
            .toInt();
        if (chroma > 28) {
          coloredInkPixels++;
          final weight = chroma - 28;
          chromaRed += c.red * weight;
          chromaGreen += c.green * weight;
          chromaBlue += c.blue * weight;
          chromaSamples += weight;
        }

        if (lum < darkest) {
          darkest = lum;
          darkRed = c.red;
          darkGreen = c.green;
          darkBlue = c.blue;
          darkSamples = 1;
        } else if (lum <= darkest + 25) {
          darkRed += c.red;
          darkGreen += c.green;
          darkBlue += c.blue;
          darkSamples++;
        }
      }
    }

    final isColoredText = inkPixels > 0 &&
        (coloredInkPixels / inkPixels) >= 0.20 &&
        chromaSamples > 0;

    final textColor = isColoredText
        ? Color.fromARGB(
      255,
      chromaRed ~/ chromaSamples,
      chromaGreen ~/ chromaSamples,
      chromaBlue ~/ chromaSamples,
    )
        : (darkSamples == 0
        ? Colors.black
        : Color.fromARGB(
      255,
      darkRed ~/ darkSamples,
      darkGreen ~/ darkSamples,
      darkBlue ~/ darkSamples,
    ));

    // Bold glyphs fill >24% of their bounding box with heavy core ink
    final strokeDensity =
    totalPixels > 0 ? (heavyInkPixels / totalPixels) : 0.0;
    final detectedBold = strokeDensity >= 0.24;

    results.add(_SampledLineStyle(
      color: textColor,
      backgroundColor: bgColor,
      isBold: detectedBold,
    ));
  }

  rendered.dispose();
  codec.dispose();
  return results;
}

