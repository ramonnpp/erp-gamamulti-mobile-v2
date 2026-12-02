import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_database_service.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/attachment_viewer.dart';

class AdminLeaveDetailSheet extends StatefulWidget {
  final Map<String, dynamic> record;
  final bool isSick;
  final VoidCallback onDelete;

  const AdminLeaveDetailSheet({
    super.key,
    required this.record,
    required this.isSick,
    required this.onDelete,
  });

  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> record,
    required bool isSick,
    required VoidCallback onDelete,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AdminLeaveDetailSheet(
        record: record,
        isSick: isSick,
        onDelete: onDelete,
      ),
    );
  }

  @override
  State<AdminLeaveDetailSheet> createState() => _AdminLeaveDetailSheetState();
}

class _AdminLeaveDetailSheetState extends State<AdminLeaveDetailSheet> {
  Uint8List? _bytes;
  String _mime = '';
  String _fileName = 'Lampiran';
  bool _loadingAtt = false;

  Map<String, dynamic> get r => widget.record;
  bool get _hasAttachment => r['has_attachment'] == true;

  @override
  void initState() {
    super.initState();
    _fileName = (r['attachment_name']?.toString() ?? '').isNotEmpty
        ? r['attachment_name'].toString()
        : 'Lampiran';
    if (widget.isSick && _hasAttachment) _loadAttachment();
  }

  Future<void> _loadAttachment() async {
    final id = int.tryParse(r['id']?.toString() ?? '');
    if (id == null) return;
    setState(() => _loadingAtt = true);

    final att = await AdminDatabaseService().getSickLeaveAttachment(id);
    if (!mounted) return;

    final raw = att?['bytes'];
    Uint8List? bytes;
    if (raw is Uint8List) {
      bytes = raw;
    } else if (raw is List) {
      bytes = Uint8List.fromList(List<int>.from(raw));
    }

    final name = att?['name']?.toString() ?? '';
    setState(() {
      _loadingAtt = false;
      _bytes = (bytes != null && bytes.isNotEmpty) ? bytes : null;
      _mime = att?['mime']?.toString() ?? '';
      if (name.isNotEmpty) _fileName = name;
    });
  }

  Future<void> _download() async {
    if (_bytes == null) await _loadAttachment();
    if (!mounted) return;
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) {
      CustomSnackbar.error(context, 'Isi lampiran kosong');
      return;
    }
    await downloadAttachment(
      context,
      bytes: bytes,
      fileName: AttachmentUtils.fileNameFor(_fileName, _mime),
    );
  }

  void _openImage() {
    final bytes = _bytes;
    if (bytes == null) return;
    showFullscreenImage(
      context,
      bytes: bytes,
      fileName: AttachmentUtils.fileNameFor(_fileName, _mime),
      onDownload: _download,
    );
  }

  // ----------------------------- Warna & badge -----------------------------

  Color _statusColor(String s) {
    switch (s) {
      case 'Sedang Berlangsung':
        return const Color(0xFF15803D);
      case 'Akan Datang':
        return const Color(0xFF4338CA);
      default:
        return const Color(0xFF475569);
    }
  }

  Color _statusBg(String s) {
    switch (s) {
      case 'Sedang Berlangsung':
        return const Color(0xFFDCFCE7);
      case 'Akan Datang':
        return const Color(0xFFEEF2FF);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Color _kindColor(String k) =>
      k == 'Cuti' ? const Color(0xFF0369A1) : const Color(0xFFB45309);

  Color _kindBg(String k) =>
      k == 'Cuti' ? const Color(0xFFE0F2FE) : const Color(0xFFFEF3C7);

  // ---------------------------------- BUILD --------------------------------

  @override
  Widget build(BuildContext context) {
    final userName = r['user_name']?.toString() ?? '-';
    final userRole = r['user_role']?.toString() ?? 'Staff';
    final kind = r['_kind']?.toString() ?? '-';
    final detailType = r['_detailType']?.toString() ?? '-';
    final status = r['_status']?.toString() ?? '-';
    final startDate = r['_startDateParsed'] as DateTime?;
    final endDate = r['_endDateParsed'] as DateTime?;
    final reason = r['reason']?.toString() ?? '';
    final createdAtRaw = r['created_at']?.toString() ?? '';
    final createdAt = createdAtRaw.isNotEmpty
        ? DateTime.tryParse(createdAtRaw)
        : null;
    final days = (startDate != null && endDate != null)
        ? endDate.difference(startDate).inDays + 1
        : null;

    final dateFmt = DateFormat('EEE, dd MMM yyyy', 'id_ID');
    final primary = AppTheme.primaryColor;
    final primaryDark = Color.lerp(primary, Colors.black, 0.25)!;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // HERO HEADER
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [primary, primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: Colors.white,
                              child: Text(
                                userName.isNotEmpty
                                    ? userName[0].toUpperCase()
                                    : '?',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    userName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    userRole,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _chip(kind, _kindBg(kind), _kindColor(kind)),
                            _chip(
                              status,
                              _statusBg(status),
                              _statusColor(status),
                            ),
                            _chip(
                              'ID #${r['id'] ?? '-'}',
                              Colors.white.withValues(alpha: 0.18),
                              Colors.white,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // JADWAL
                  _card(
                    title: 'Jadwal',
                    icon: Icons.calendar_month_rounded,
                    child: Column(
                      children: [
                        _infoTile(
                          Icons.play_circle_outline_rounded,
                          'Tanggal Mulai',
                          startDate != null ? dateFmt.format(startDate) : '-',
                        ),
                        const SizedBox(height: 12),
                        _infoTile(
                          Icons.flag_circle_outlined,
                          'Tanggal Selesai',
                          endDate != null ? dateFmt.format(endDate) : '-',
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.timelapse_rounded,
                                size: 18,
                                color: primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Durasi',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: primary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                days != null ? '$days hari' : '-',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // INFO PENGAJUAN
                  _card(
                    title: 'Detail Pengajuan',
                    icon: Icons.info_outline_rounded,
                    child: Column(
                      children: [
                        if (!widget.isSick) ...[
                          _infoTile(
                            Icons.category_outlined,
                            'Jenis Cuti',
                            detailType,
                          ),
                          const SizedBox(height: 12),
                        ],
                        _infoTile(
                          Icons.schedule_rounded,
                          'Diajukan Pada',
                          createdAt != null
                              ? DateFormat(
                                  'dd MMM yyyy, HH:mm',
                                  'id_ID',
                                ).format(createdAt)
                              : '-',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ALASAN
                  _card(
                    title: 'Alasan',
                    icon: Icons.notes_rounded,
                    child: Text(
                      reason.isNotEmpty
                          ? reason
                          : 'Tidak ada alasan dicantumkan.',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.55,
                        color: reason.isNotEmpty
                            ? AppTheme.textPrimary
                            : AppTheme.textSecondary,
                        fontStyle: reason.isNotEmpty
                            ? FontStyle.normal
                            : FontStyle.italic,
                      ),
                    ),
                  ),

                  // LAMPIRAN (hanya izin/sakit)
                  if (widget.isSick) ...[
                    const SizedBox(height: 12),
                    _card(
                      title: 'Lampiran',
                      icon: Icons.attach_file_rounded,
                      child: _buildAttachment(),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // AKSI
          Container(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.of(context).padding.bottom + 16,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Tutup'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onDelete();
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text(
                      'Hapus',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      backgroundColor: AppTheme.errorColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachment() {
    if (!_hasAttachment) {
      return const Row(
        children: [
          Icon(Icons.block_rounded, size: 18, color: AppTheme.textSecondary),
          SizedBox(width: 10),
          Text(
            'Tidak ada lampiran',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    if (_loadingAtt) {
      return const SizedBox(
        height: 160,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final isImage = _bytes != null && AttachmentUtils.isImage(_fileName, _mime);
    final isPdf = AttachmentUtils.isPdf(_fileName, _mime);
    final ext = AttachmentUtils.resolveExt(_fileName, _mime).toUpperCase();
    final color = isImage
        ? const Color(0xFF10B981)
        : (isPdf ? const Color(0xFFEF4444) : AppTheme.primaryColor);
    final icon = isImage
        ? Icons.image_rounded
        : (isPdf ? Icons.picture_as_pdf_rounded : Icons.attach_file_rounded);

    if (_bytes == null) {
      return const Text(
        'Isi lampiran tidak ditemukan.',
        style: TextStyle(
          fontSize: 13,
          color: AppTheme.textSecondary,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isImage) ...[
          GestureDetector(
            onTap: _openImage,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(
                    _bytes!,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.zoom_in_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Ketuk untuk memperbesar',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$ext  •  ${AttachmentUtils.formatSize(_bytes!.length)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text(
              'Download',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 46),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------ Widget kecil ------------------------------

  Widget _card({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 18, color: AppTheme.primaryColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}
