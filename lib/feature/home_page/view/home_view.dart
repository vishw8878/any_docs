import 'dart:math' as math;

import 'package:any_docs/core/utils/app_colour.dart';
import 'package:any_docs/feature/home_page/controller/home_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get/get.dart';

class HomePageView extends GetView<HomePageController> {
  const HomePageView({super.key});

  static const _ink = Color(0xFF211A1B);
  static const _muted = Color(0xFF797276);
  static const _canvas = Color(0xFFF7F5F5);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final contentWidth = constraints.maxWidth > 900
                ? 860.0
                : constraints.maxWidth;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: contentWidth),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeader(),
                            const SizedBox(height: 24),
                            _buildHero(),
                            const SizedBox(height: 30),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Your tools',
                                        style: TextStyle(
                                          color: _ink,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Choose what you want to do',
                                        style: TextStyle(
                                          color: _muted,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(30),
                                    border: Border.all(
                                      color: const Color(0xFFECE6E7),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      '5 tools',
                                      style: TextStyle(
                                        color: appColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 15),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final horizontalInset = math.max(
                        0.0,
                        (constraints.crossAxisExtent - 860) / 2,
                      );
                      final maxWidth = constraints.crossAxisExtent -
                          horizontalInset * 2;
                      final crossAxisCount = maxWidth > 650 ? 3 : 2;
                      return SliverPadding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalInset,
                        ),
                        sliver: SliverGrid.builder(
                          itemCount: _tools.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 13,
                            mainAxisSpacing: 13,
                            childAspectRatio:
                                crossAxisCount == 2 ? 1.15 : 1.2,
                          ),
                          itemBuilder: (context, index) => _ToolCard(
                            tool: _tools[index],
                            onTap: _tools[index]
                                .onTap(controller, _showImagePickerSheet),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader() => Row(
        children: [
          Container(
            height: 46,
            width: 46,
            decoration: BoxDecoration(
              color: appColor,
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: appColor.withValues(alpha: 0.18),
                  blurRadius: 14,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: const Icon(
              Icons.description_rounded,
              color: Colors.white,
              size: 25,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ANY DOCS',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Your document workspace',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Exit app',
            onPressed: _showExitDialog,
            style: IconButton.styleFrom(
              foregroundColor: appColor,
              backgroundColor: Colors.white,
              fixedSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.logout_rounded, size: 20),
          ),
        ],
      );

  Widget _buildHero() => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 22, 20, 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [appColor, const Color(0xFF761D29)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(25),
          boxShadow: [
            BoxShadow(
              color: appColor.withValues(alpha: 0.22),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -15,
              top: -26,
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 120,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Text(
                    'DOCUMENT TOOLKIT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  'All your files,\none simple workspace.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Open, edit, and convert your documents.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 19),
                FilledButton.icon(
                  onPressed: controller.onPdfButtonPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: appColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text(
                    'Open a PDF',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  void _showImagePickerSheet() {
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 26),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE6E1E2),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 19),
              const Text(
                'Create a PDF from images',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Choose where to get your images',
                style: TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 21),
              Row(
                children: [
                  if (!kIsWeb) Expanded(
                    child: _ImageOption(
                      image: kIsWeb ? 'assets/gallery.png' : 'assets/camera.png',
                      title: kIsWeb ? 'Choose images' : 'Camera',
                      onTap: () {
                        Get.back();
                        controller.openGallery.value = false;
                        controller.convertImageToPdf();
                      },
                    ),
                  ),
                  if (!kIsWeb) const SizedBox(width: 13),
                  Expanded(
                    child: _ImageOption(
                      image: 'assets/gallery.png',
                      title: 'Gallery',
                      onTap: () {
                        Get.back();
                        controller.openGallery.value = true;
                        controller.convertImageToPdf();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  void _showExitDialog() {
    Get.dialog(
      AlertDialog(
        icon: Icon(Icons.logout_rounded, color: appColor),
        title: const Text('Exit Any Docs?'),
        content: const Text('Do you want to close the application?'),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Get.back();
              await controller.logout();
            },
            child: const Text('Exit'),
          ),
        ],
      ),
    );
  }

  List<_HomeTool> get _tools => [
        _HomeTool(
          title: 'Edit PDF text',
          subtitle: 'Replace words in a PDF',
          icon: Icons.edit_note_rounded,
          color: const Color(0xFF9D303E),
          onTap: (controller, _) => controller.onEditPdfButtonPressed,
        ),
        _HomeTool(
          title: 'Open Word',
          subtitle: 'View DOC and DOCX files',
          icon: Icons.article_rounded,
          color: const Color(0xFF3367B0),
          onTap: (controller, _) => controller.onDocxButtonPressed,
        ),
        _HomeTool(
          title: 'Open Excel',
          subtitle: 'Browse XLS spreadsheets',
          icon: Icons.grid_on_rounded,
          color: const Color(0xFF34805A),
          onTap: (controller, _) => controller.onXlsButtonPressed,
        ),
        _HomeTool(
          title: 'Image to PDF',
          subtitle: 'Turn photos into a PDF',
          icon: Icons.photo_library_rounded,
          color: const Color(0xFF8B58A5),
          onTap: (_, showSheet) => showSheet,
        ),
      ];
}

class _HomeTool {
  const _HomeTool({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback Function(HomePageController, VoidCallback) onTap;
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.onTap});

  final _HomeTool tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFECE7E8)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x08000000),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      height: 42,
                      width: 42,
                      decoration: BoxDecoration(
                        color: tool.color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(tool.icon, color: tool.color, size: 23),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_outward_rounded,
                      size: 17,
                      color: tool.color.withValues(alpha: 0.7),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: HomePageView._ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tool.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: HomePageView._muted,
                        fontSize: 11.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _ImageOption extends StatelessWidget {
  const _ImageOption({
    required this.image,
    required this.title,
    required this.onTap,
  });

  final String image;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFFAF8F8),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(image, height: 78, width: 78),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: appColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
