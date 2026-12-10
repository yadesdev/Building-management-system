import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../localization/app_localizations.dart';
import '../services/local_file_service.dart';
import 'right_side_sheet.dart';

/// Offline in-app viewer for uploaded room photos, tenant IDs, PDFs, and text documents.
class DocumentViewerDialog extends StatelessWidget {
  final String title;
  final String filePath;

  const DocumentViewerDialog({
    super.key,
    required this.title,
    required this.filePath,
  });

  static bool isImagePath(String? path) => LocalFileService.isImagePath(path);
  static bool isTextPath(String? path) => LocalFileService.isTextPath(path);
  static bool isPdfPath(String? path) => LocalFileService.isPdfPath(path);

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String filePath,
  }) {
    return showRightSideSheet<void>(
      context: context,
      width: 780,
      builder: (_) => DocumentViewerDialog(title: title, filePath: filePath),
    );
  }

  Future<void> _openExternally(BuildContext context) async {
    final opened = await LocalFileService.openExternally(
      File(filePath).absolute.uri,
    );
    if (!context.mounted || opened) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(context.tr('fileOpenError')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final file = File(filePath);
    final exists = file.existsSync();
    final fileName = p.basename(filePath);
    final ext = p.extension(filePath).toLowerCase();

    return RightSideSheetLayout(
      title: title,
      subtitle: exists
          ? '$fileName · ${LocalFileService.formatFileSize(filePath)}'
          : fileName,
      icon: isImagePath(filePath)
          ? Icons.image_rounded
          : isPdfPath(filePath)
          ? Icons.picture_as_pdf_rounded
          : Icons.description_rounded,
      headerActions: [
        if (exists) ...[
          OutlinedButton.icon(
            onPressed: () => _openExternally(context),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(context.tr('openExternally')),
          ),
          const SizedBox(width: 6),
        ],
      ],
      body: !exists
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.broken_image_outlined,
                      size: 56,
                      color: Colors.black38,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.tr('customerFileMissing'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      filePath,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : _buildViewerContent(context, file, ext),
    );
  }

  Widget _buildViewerContent(BuildContext context, File file, String ext) {
    if (isImagePath(filePath)) {
      return Container(
        color: const Color(0xff141b19),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.5,
                child: Image.file(
                  file,
                  fit: BoxFit.contain,
                  errorBuilder: (_, error, _) => Text(
                    context.tr('imagePreviewError'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 12,
              right: 16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    context.tr('zoomInstructions'),
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isPdfPath(filePath)) {
      return PdfPreview(
        build: (_) => file.readAsBytes(),
        useActions: false,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: p.basename(filePath),
        loadingWidget: const Center(child: CircularProgressIndicator()),
        onError: (_, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 48,
                  color: Colors.black38,
                ),
                const SizedBox(height: 12),
                Text(context.tr('pdfPreviewError')),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _openExternally(context),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(context.tr('openSystemViewer')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (isTextPath(filePath)) {
      try {
        final content = file.readAsStringSync();
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        );
      } catch (_) {
        return Center(child: Text(context.tr('fileReadError')));
      }
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.insert_drive_file_outlined,
                size: 48,
                color: Colors.black54,
              ),
              const SizedBox(height: 14),
              Text(
                p.basename(filePath),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${context.tr('fileType')} · ${ext.isEmpty ? context.tr('document') : ext.toUpperCase()} · ${context.tr('fileSize')} · ${LocalFileService.formatFileSize(filePath)}',
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => _openExternally(context),
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(context.tr('openSystemViewer')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
