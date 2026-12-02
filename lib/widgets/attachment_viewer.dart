import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'custom_snackbar.dart';

class AttachmentUtils {
  AttachmentUtils._();

  static const _imageExts = ['jpg', 'jpeg', 'png', 'webp', 'gif'];

  static String _extOf(String name) =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';

  static String _extFromMime(String mime) {
    if (mime == 'application/pdf') return 'pdf';
    if (mime.startsWith('image/')) {
      final sub = mime.split('/').last;
      return sub == 'jpeg' ? 'jpg' : sub;
    }
    if (mime == 'application/msword') return 'doc';
    if (mime ==
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document') {
      return 'docx';
    }
    return '';
  }

  static String resolveExt(String name, String mime) {
    final e = _extOf(name);
    if (e.isNotEmpty) return e;
    final m = _extFromMime(mime);
    return m.isNotEmpty ? m : 'bin';
  }

  /// Nama file yang dipastikan punya ekstensi.
  static String fileNameFor(String name, String mime) {
    final base = name.trim().isEmpty ? 'lampiran' : name.trim();
    if (_extOf(base).isNotEmpty) return base;
    return '$base.${resolveExt(base, mime)}';
  }

  static bool isImage(String name, String mime) =>
      mime.startsWith('image/') || _imageExts.contains(resolveExt(name, mime));

  static bool isPdf(String name, String mime) =>
      resolveExt(name, mime) == 'pdf';

  static String formatSize(int bytes) {
    if (bytes <= 0) return '-';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Simpan lampiran lewat dialog "Simpan sebagai" (pilih lokasi penyimpanan),
/// sama seperti yang dipakai di ExportService.
Future<void> downloadAttachment(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
}) async {
  try {
    final savedPath = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(data: bytes, fileName: fileName),
    );
    if (!context.mounted) return;
    if (savedPath == null) {
      CustomSnackbar.error(context, 'Penyimpanan dibatalkan');
      return;
    }
    CustomSnackbar.success(context, 'Tersimpan: $fileName');
  } catch (e) {
    if (context.mounted) {
      CustomSnackbar.error(context, 'Gagal menyimpan: $e');
    }
  }
}

/// Gambar layar penuh dengan zoom (pinch) dan tombol download.
Future<void> showFullscreenImage(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
  required VoidCallback onDownload,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: onDownload,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text(
                      'Download',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
