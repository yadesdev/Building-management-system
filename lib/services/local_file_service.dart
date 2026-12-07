import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

  /// Picks a file via native file picker and copies its bytes into local app storage
  /// so it remains available offline even across content:// URIs or moved source files.
  static Future<String?> pickAndStoreFile({
    FileType type = FileType.any,
    String prefix = 'doc',
  }) async {
    final result = await FilePicker.pickFiles(type: type);
    if (result.isEmpty) return null;

    final picked = result.first;
    final dir = await getApplicationSupportDirectory();
    final docs = Directory(p.join(dir.path, 'documents'));
    await docs.create(recursive: true);

    final safeName = p
        .basename(picked.name)
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final destPath = p.join(
      docs.path,
      '${DateTime.now().millisecondsSinceEpoch}_${prefix}_$safeName',
    );

    final localPath = picked.path;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      await File(localPath).copy(destPath);
    } else {
      final bytes = await picked.readAsBytes();
      await File(destPath).writeAsBytes(bytes, flush: true);
    }

    if (type == FileType.image && !_hasImageHeader(destPath)) {
      await File(destPath).delete();
      throw const FormatException('The selected file is not a valid image.');
    }
    return destPath;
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
