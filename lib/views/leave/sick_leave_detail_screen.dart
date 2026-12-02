import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/app_theme.dart';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/attachment_viewer.dart';
import '../../services/database_service.dart';

class SickLeaveDetailScreen extends StatefulWidget {
  final Map<String, dynamic> leave;
  const SickLeaveDetailScreen({super.key, required this.leave});

  @override
  State<SickLeaveDetailScreen> createState() => _SickLeaveDetailScreenState();
}

class _SickLeaveDetailScreenState extends State<SickLeaveDetailScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  Uint8List? _bytes;
  bool _loadingAttachment = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
        );
    _animController.forward();

    // Jika data sudah ada di memori, langsung pakai
    final raw = _rawData;
    if (raw != null) _bytes = Uint8List.fromList(raw);

    if (_hasAttachment && _bytes == null) _loadAttachment();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ----------------------------- Helper tanggal -----------------------------

  String _formatDateId(String? raw) {
    if (raw == null || raw.isEmpty) return '-';
    try {
      final d = DateTime.parse(raw.split(' ')[0]);
      return DateFormat('EEEE, dd MMMM yyyy', 'id_ID').format(d);
    } catch (_) {
      return raw;
    }
  }

  int _durationDays() {
    try {
      final s = DateTime.parse(
        widget.leave['start_date'].toString().split(' ')[0],
      );
      final e = DateTime.parse(
        widget.leave['end_date'].toString().split(' ')[0],
      );
      return e.difference(s).inDays + 1;
    } catch (_) {
      return 1;
    }
  }

  String _statusOf(Map<String, dynamic> leave) {
    final now = DateTime.now();
    try {
      final s = DateTime.parse(leave['start_date'].toString().split(' ')[0]);
      final e = DateTime.parse(leave['end_date'].toString().split(' ')[0]);
      if (now.isBefore(s)) return 'Akan Datang';
      if (now.isAfter(e)) return 'Selesai';
      return 'Sedang Berlangsung';
    } catch (_) {
      return 'Selesai';
    }
  }

  // ----------------------------- Helper lampiran ----------------------------

  String _baseName(String path) => path.split(RegExp(r'[\\/]')).last;

  List<int>? get _rawData {
    final d = widget.leave['attachment_data'];
    return (d is List && d.isNotEmpty) ? List<int>.from(d) : null;
  }

  bool get _hasAttachment {
    if (widget.leave['has_attachment'] == true) return true;
    final p = widget.leave['attachment_path']?.toString() ?? '';
    return p.isNotEmpty || _rawData != null;
  }

  String get _attachmentName {
    final fromDb = widget.leave['attachment_name']?.toString();
    if (fromDb != null && fromDb.isNotEmpty) return fromDb;
    final p = widget.leave['attachment_path']?.toString();
    if (p != null && p.isNotEmpty) return _baseName(p);
    return 'Lampiran';
  }

  String? get _attachmentMime {
    final m = widget.leave['attachment_mime']?.toString();
    return (m != null && m.isNotEmpty) ? m : null;
  }

  bool get _isImage =>
      AttachmentUtils.isImage(_attachmentName, _attachmentMime ?? '');
  bool get _isPdf =>
      AttachmentUtils.isPdf(_attachmentName, _attachmentMime ?? '');

  IconData get _fileIcon {
    if (_isImage) return Icons.image_rounded;
    if (_isPdf) return Icons.picture_as_pdf_rounded;
    final e = AttachmentUtils.resolveExt(
      _attachmentName,
      _attachmentMime ?? '',
    );
    if (e == 'doc' || e == 'docx') return Icons.description_rounded;
    return Icons.attach_file_rounded;
  }

  Color get _fileColor {
    if (_isImage) return const Color(0xFF10B981);
    if (_isPdf) return const Color(0xFFEF4444);
    return AppTheme.primaryColor;
  }

  /// Ambil isi lampiran: dari memori, file lokal, atau dari database.
  Future<Uint8List?> _loadAttachment() async {
    if (_bytes != null) return _bytes;
    _loadingAttachment = true;

    Uint8List? result;
    String? filePath = widget.leave['attachment_path']?.toString();

    if (filePath == null ||
        filePath.isEmpty ||
        !await File(filePath).exists()) {
      final id = int.tryParse(widget.leave['id']?.toString() ?? '');
      if (id != null) {
        filePath = await DatabaseService().getAttachmentFile(
          leaveId: id,
          suggestedName: _attachmentName,
        );
      }
    }

    if (filePath != null && await File(filePath).exists()) {
      result = await File(filePath).readAsBytes();
    }

    if (!mounted) return result;
    setState(() {
      _bytes = result;
      _loadingAttachment = false;
    });
    return result;
  }

  Future<void> _download() async {
    final bytes = await _loadAttachment();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      CustomSnackbar.error(context, 'File lampiran tidak ditemukan');
      return;
    }
    await downloadAttachment(
      context,
      bytes: bytes,
      fileName: AttachmentUtils.fileNameFor(
        _attachmentName,
        _attachmentMime ?? '',
      ),
    );
  }

  Future<void> _openImage() async {
    final bytes = await _loadAttachment();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      CustomSnackbar.error(context, 'Gambar tidak ditemukan');
      return;
    }
    showFullscreenImage(
      context,
      bytes: bytes,
      fileName: AttachmentUtils.fileNameFor(
        _attachmentName,
        _attachmentMime ?? '',
      ),
      onDownload: _download,
    );
  }

  // --------------------------------- BUILD ----------------------------------

  @override
  Widget build(BuildContext context) {
    final hasAttachment = _hasAttachment;
    final days = _durationDays();
    final status = _statusOf(widget.leave);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // HEADER
              SliverToBoxAdapter(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.95, end: 1.0),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    return Transform.scale(
                      scale: scale,
                      alignment: Alignment.topCenter,
                      child: child,
                    );
                  },
                  child: Container(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      MediaQuery.of(context).padding.top + 12,
                      20,
                      28,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFF064E3B),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                status,
                                style: const TextStyle(
                                  color: Color(0xFF064E3B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          widget.leave['leave_type']?.toString() ??
                              'Sakit / Izin',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Total Durasi: $days Hari Kerja',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // KONTEN
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // WAKTU PELAKSANAAN
                    const _SectionLabel('WAKTU PELAKSANAAN'),
                    const SizedBox(height: 10),
                    _WhiteCard(
                      child: Column(
                        children: [
                          _timeCardRow(
                            Icons.medical_services_rounded,
                            'Mulai Izin / Sakit',
                            _formatDateId(
                              widget.leave['start_date']?.toString(),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                          ),
                          _timeCardRow(
                            Icons.event_available_rounded,
                            'Selesai Izin / Sakit',
                            _formatDateId(widget.leave['end_date']?.toString()),
                          ),
                          if (widget.leave['created_at'] != null) ...[
                            const Padding(
                              padding: EdgeInsets.only(top: 16, bottom: 4),
                              child: Divider(
                                height: 1,
                                color: Color(0xFFF1F5F9),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Diajukan Pada',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF94A3B8),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  _formatDateId(
                                    widget.leave['created_at']?.toString(),
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF1E293B),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // CATATAN / ALASAN
                    const _SectionLabel('CATATAN / ALASAN'),
                    const SizedBox(height: 10),
                    _WhiteCard(
                      radius: 24,
                      child: Text(
                        (widget.leave['reason']?.toString().isNotEmpty ?? false)
                            ? widget.leave['reason'].toString()
                            : 'Tidak ada catatan alasan yang dilampirkan.',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF334155),
                          height: 1.6,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // LAMPIRAN SURAT DOKTER
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const _SectionLabel('LAMPIRAN SURAT DOKTER'),
                        if (hasAttachment)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'Ada Lampiran',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF047857),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _WhiteCard(
                      radius: 24,
                      child: hasAttachment
                          ? _buildAttachment()
                          : const Row(
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: Color(0xFF94A3B8),
                                  size: 20,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Tidak ada lampiran surat dokter untuk pengajuan ini.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 32),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAttachment() {
    final hasImageBytes = _bytes != null && _isImage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loadingAttachment && _bytes == null)
          const SizedBox(
            height: 160,
            child: Center(child: CircularProgressIndicator()),
          ),

        // Gambar: ketuk untuk memperbesar
        if (hasImageBytes) ...[
          GestureDetector(
            onTap: _openImage,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.memory(
                    _bytes!,
                    height: 200,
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
          const SizedBox(height: 14),
        ],

        // Info file (PDF / lainnya tanpa preview)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _fileColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_fileIcon, color: _fileColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _attachmentName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      AttachmentUtils.resolveExt(
                        _attachmentName,
                        _attachmentMime ?? '',
                      ).toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _fileColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Tombol download
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(
              _isPdf
                  ? 'Download PDF'
                  : (_isImage ? 'Download Gambar' : 'Download Lampiran'),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF064E3B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _timeCardRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F8F5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: const Color(0xFF064E3B), size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF94A3B8),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: Color(0xFF64748B),
        letterSpacing: 1.0,
      ),
    );
  }
}

class _WhiteCard extends StatelessWidget {
  final Widget child;
  final double radius;
  const _WhiteCard({required this.child, this.radius = 24});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}
