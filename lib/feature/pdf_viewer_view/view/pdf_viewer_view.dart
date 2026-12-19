import 'package:any_docs/core/utils/app_colour.dart';
import 'package:any_docs/feature/pdf_viewer_view/controller/pdf_viewer_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:get/get.dart';
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:share_plus/share_plus.dart';

class PdfViewerPage extends GetView<PdfViewerController> {
  const PdfViewerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final title = controller.fileName.length > 18
        ? '${controller.fileName.substring(0, 18)}...'
        : controller.fileName;

    return Material(
      child: PopScope(
        canPop: true,
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: Get.back,
              icon: Icon(
                Icons.arrow_back,
                color: whiteColor,
              ),
            ),
            backgroundColor: Colors.red[900],
            title: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.normal,
                color: whiteColor,
              ),
            ),
            actions: [
              if (kIsWeb && controller.webPdfController != null)
                pdfx.PdfPageNumber(
                  controller: controller.webPdfController!,
                  builder: (context, state, page, pagesCount) {
                    if (pagesCount != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        controller.updateTotalPages(pagesCount);
                        controller.updateCurrentPage(page);
                      });
                    }
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Center(
                        child: Text(
                          '$page/${pagesCount ?? 0}',
                          style: TextStyle(color: whiteColor),
                        ),
                      ),
                    );
                  },
                )
              else
                Obx(
                  () => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Center(
                      child: Text(
                        '${controller.currentPage.value}/${controller.totalPages.value}',
                        style: TextStyle(color: whiteColor),
                      ),
                    ),
                  ),
                ),
              IconButton(
                icon: Icon(
                  Icons.keyboard_double_arrow_down_rounded,
                  color: whiteColor,
                ),
                tooltip: 'Go to last page',
                onPressed: controller.goToLastPage,
              ),
              IconButton(
                icon: Icon(
                  Icons.numbers_rounded,
                  color: whiteColor,
                ),
                tooltip: 'Go to page',
                onPressed: controller.showGoToPageDialog,
              ),
              IconButton(
                icon: Icon(
                  Icons.share,
                  color: whiteColor,
                ),
                tooltip: 'Share',
                onPressed: () async {
                  if (controller.fileBytes != null) {
                    await Share.shareXFiles([
                      XFile.fromData(
                        controller.fileBytes!,
                        name: controller.fileName,
                        mimeType: 'application/pdf',
                      ),
                    ]);
                  } else if (controller.filePath.isNotEmpty) {
                    await Share.shareXFiles(
                      [XFile(controller.filePath)],
                      sharePositionOrigin: Rect.fromCircle(
                        radius: Get.width * 0.25,
                        center: const Offset(0, 0),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          body: kIsWeb && controller.webPdfController != null
              ? pdfx.PdfViewPinch(
                  controller: controller.webPdfController!,
                  builders: pdfx.PdfViewPinchBuilders<pdfx.DefaultBuilderOptions>(
                    options: const pdfx.DefaultBuilderOptions(),
                    documentLoaderBuilder: (_) =>
                        const Center(child: CircularProgressIndicator()),
                    pageLoaderBuilder: (_) =>
                        const Center(child: CircularProgressIndicator()),
                    errorBuilder: (_, error) =>
                        Center(child: Text('Unable to render PDF: $error')),
                  ),
                )
              : PDFView(
            fitPolicy: FitPolicy.BOTH,
            filePath: controller.filePath,
            enableSwipe: true,
            swipeHorizontal: false,
            autoSpacing: false,
            pageFling: false,
            onRender: (pages) {
              controller.updateTotalPages(pages ?? 0);
            },
            onError: (error) {
              debugPrint(error.toString());
            },
            onPageError: (page, error) {
              debugPrint('$page: ${error.toString()}');
            },
            onViewCreated: controller.setPdfViewController,
            onPageChanged: (int? page, int? total) {
              if (page != null) {
                controller.updateCurrentPage(page);
              } else {
                controller.currentPage.value = 0;
              }

              if (total != null) {
                controller.updateTotalPages(total);
              }
            },
          ),
        ),
      ),
    );
  }
}
