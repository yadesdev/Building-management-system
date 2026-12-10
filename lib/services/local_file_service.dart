import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Handles offline local storage and type detection for uploaded photos, IDs, and agreements.
class LocalFileService {
  static const _imageExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.bmp',
  };

  static const _textExtensions = {'.txt', '.md', '.csv', '.json', '.log'};

  static const _exportChannel = MethodChannel('bms_et/export_file');

  static Future<Uri?> saveExport({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
    required String title,
    required String cancelLabel,
    required String saveLabel,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      final path = await _exportChannel.invokeMethod<String>('selectSavePath', {
        'title': title,
        'filename': filename,
        'cancel': cancelLabel,
        'accept': saveLabel,
      });
      if (path == null) return null;
      final file = await File(path).writeAsBytes(bytes, flush: true);
      return file.uri;
    }
    return FilePicker.saveFile(
      fileName: filename,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: title,
    );
  }

  static Future<({String filename, Uint8List bytes})?> pickSpreadsheet({
    required String title,
    required String cancelLabel,
    required String openLabel,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      try {
        final path = await _exportChannel.invokeMethod<String>(
          'selectSpreadsheet',
          {'title': title, 'cancel': cancelLabel, 'accept': openLabel},
        );
        if (path == null) return null;
        return (
          filename: p.basename(path),
          bytes: await File(path).readAsBytes(),
        );
      } on MissingPluginException {
        // The Flutter picker remains available on older Linux runners.
      }
    }
    final picked = await FilePicker.pickFile(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
    );
    if (picked == null) return null;
    return (filename: picked.name, bytes: await picked.readAsBytes());
  }

  static Future<bool> openExternally(Uri uri) async {
    if (!kIsWeb && uri.scheme == 'file') {
      final path = uri.toFilePath();
      if (await FileSystemEntity.type(path) == FileSystemEntityType.notFound) {
        return false;
      }
    }
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (error) {
      debugPrint('Could not open using the system launcher: $error');
    }
    if (!kIsWeb && Platform.isLinux && uri.scheme == 'file') {
      try {
        final result = await Process.run('xdg-open', [uri.toFilePath()]);
        return result.exitCode == 0;
      } on ProcessException {
        return false;
      }
    }
    return false;
  }

  /// Picks a file via native file picker and copies its bytes into local app storage
  /// so it remains available offline even across content:// URIs or moved source files.
  static Future<String?> pickAndStoreFile({
    FileType type = FileType.any,
    String prefix = 'doc',
  }) async {
    final picked = await FilePicker.pickFile(type: type);
    if (picked == null) return null;

    final docs = await _documentsDirectory();
    final safeName = p
        .basename(picked.name)
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final destPath = p.join(
      docs.path,
      '${DateTime.now().millisecondsSinceEpoch}_${prefix}_$safeName',
    );
    await _copyFile(picked, destPath);

    if (type == FileType.image && !_hasImageHeader(destPath)) {
      await File(destPath).delete();
      throw const FormatException('The selected file is not a valid image.');
    }
    return destPath;
  }

  static Future<List<String>> pickOtherDocuments() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Add customer documents',
    );
    if (files.isEmpty) return const [];

    final docs = await _documentsDirectory();
    final paths = <String>[];
    try {
      for (final file in files) {
        final directory = await docs.createTemp('customer_');
        final filename = p.basename(file.name);
        final path = p.join(
          directory.path,
          filename == '.' || filename == '..' || filename.isEmpty
              ? 'document'
              : filename,
        );
        paths.add(path);
        await _copyFile(file, path);
      }
      return paths;
    } catch (_) {
      await discardOtherDocuments(paths);
      rethrow;
    }
  }

  static Future<void> discardOtherDocuments(List<String> paths) async {
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
        await file.parent.delete();
      } on FileSystemException {
        // Preserve the original upload error if cleanup fails.
      }
    }
  }

  static Future<Directory> _documentsDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'documents')).create(recursive: true);
  }

  static Future<void> _copyFile(PlatformFile file, String path) async {
    final source = file.path;
    if (source != null && source.isNotEmpty && await File(source).exists()) {
      await File(source).copy(path);
    } else {
      await File(path).writeAsBytes(await file.readAsBytes(), flush: true);
    }
  }

  static bool isImagePath(String? path) {
    if (path == null || path.isEmpty) return false;
    if (!_imageExtensions.contains(p.extension(path).toLowerCase())) {
      return false;
    }
    return _hasImageHeader(path);
  }

  static bool isPdfPath(String? path) {
    if (path == null || path.isEmpty) return false;
    if (p.extension(path).toLowerCase() == '.pdf') return true;
    return _hasPdfHeader(path);
  }

  static bool isTextPath(String? path) {
    if (path == null || path.isEmpty) return false;
    return _textExtensions.contains(p.extension(path).toLowerCase());
  }

  static String formatFileSize(String path) {
    final file = File(path);
    if (!file.existsSync()) return 'Missing';
    final bytes = file.lengthSync();
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static bool _hasPdfHeader(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return false;
      final raf = f.openSync(mode: FileMode.read);
      try {
        final header = raf.readSync(4);
        return header.length == 4 &&
            header[0] == 0x25 && // %
            header[1] == 0x50 && // P
            header[2] == 0x44 && // D
            header[3] == 0x46; // F
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  static bool _hasImageHeader(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return false;
      final raf = f.openSync(mode: FileMode.read);
      try {
        final h = raf.readSync(12);
        if (h.length < 3) return false;
        // PNG: 89 50 4E 47
        if (h.length >= 4 &&
            h[0] == 0x89 &&
            h[1] == 0x50 &&
            h[2] == 0x4E &&
            h[3] == 0x47) {
          return true;
        }
        // JPEG: FF D8 FF
        if (h[0] == 0xFF && h[1] == 0xD8 && h[2] == 0xFF) {
          return true;
        }
        // GIF: 47 49 46
        if (h[0] == 0x47 && h[1] == 0x49 && h[2] == 0x46) {
          return true;
        }
        // BMP: 42 4D
        if (h[0] == 0x42 && h[1] == 0x4D) {
          return true;
        }
        // WebP: RIFF .... WEBP
        if (h.length >= 12 &&
            h[0] == 0x52 &&
            h[1] == 0x49 &&
            h[2] == 0x46 &&
            h[3] == 0x46 &&
            h[8] == 0x57 &&
            h[9] == 0x45 &&
            h[10] == 0x42 &&
            h[11] == 0x50) {
          return true;
        }
        return false;
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }
}
