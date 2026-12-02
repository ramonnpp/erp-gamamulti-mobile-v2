import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import '../../services/admin_database_service.dart';
import '../../services/admin_export_service.dart';
import '../../widgets/export_menu_button.dart';
import '../../widgets/custom_snackbar.dart';

/// Sumber data pengajuan: tabel leave_requests (cuti) atau sick_leaves (izin/sakit)
enum _RequestSource { cuti, izin }

class AdminLeaveScreen extends StatefulWidget {
  const AdminLeaveScreen({super.key});

  @override
  State<AdminLeaveScreen> createState() => _AdminLeaveScreenState();
}

class _AdminLeaveScreenState extends State<AdminLeaveScreen>
    with SingleTickerProviderStateMixin {
  final List<Map<String, dynamic>> _allData = [];
  final List<Map<String, dynamic>> _filteredList = [];
  List<Map<String, dynamic>> _employees = [];

  bool _isLoading = true;
  bool _isFilterVisible = true;

  // Filter states
  String _filterEmployeeId = 'Semua';
  String _filterKind = 'Semua';
  String _filterMonth = 'Semua';
  String _filterYear = 'Semua';

  late AnimationController _animController;

  static const _monthItems = [
    {'code': '01', 'short': 'JAN', 'full': 'Januari'},
    {'code': '02', 'short': 'FEB', 'full': 'Februari'},
    {'code': '03', 'short': 'MAR', 'full': 'Maret'},
    {'code': '04', 'short': 'APR', 'full': 'April'},
    {'code': '05', 'short': 'MEI', 'full': 'Mei'},
    {'code': '06', 'short': 'JUN', 'full': 'Juni'},
    {'code': '07', 'short': 'JUL', 'full': 'Juli'},
    {'code': '08', 'short': 'AGU', 'full': 'Agustus'},
    {'code': '09', 'short': 'SEP', 'full': 'September'},
    {'code': '10', 'short': 'OKT', 'full': 'Oktober'},
    {'code': '11', 'short': 'NOV', 'full': 'November'},
    {'code': '12', 'short': 'DES', 'full': 'Desember'},
  ];

  // Filter jenis: Cuti atau Izin/Sakit
  final List<String> _kindOptions = ['Semua', 'Cuti', 'Izin/Sakit'];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _loadInitialData();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    await Future.wait([_loadEmployees(), _loadAllRequests()]);
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final emps = await AdminDatabaseService().getAllEmployees();
      if (mounted) {
        setState(() => _employees = emps);
      }
    } catch (e) {
      debugPrint('Error load employees: $e');
    }
  }

  /// Memuat kedua sumber sekaligus lalu digabung menjadi satu daftar
  Future<void> _loadAllRequests() async {
    try {
      final results = await Future.wait([
        AdminDatabaseService().getAllLeaveRequests(),
        AdminDatabaseService().getAllSickLeaveRequests(),
      ]);

      final leaveRaw = results[0];
      final sickRaw = results[1];

      final List<Map<String, dynamic>> processed = [];

      for (final r in leaveRaw) {
        processed.add(_normalize(r, _RequestSource.cuti));
      }
      for (final r in sickRaw) {
        processed.add(_normalize(r, _RequestSource.izin));
      }

      // Urutkan terbaru dulu berdasarkan tanggal mulai
      processed.sort((a, b) {
        final da = a['_startDateParsed'] as DateTime?;
        final db = b['_startDateParsed'] as DateTime?;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });

      if (mounted) {
        setState(() {
          _allData
            ..clear()
            ..addAll(processed);
          _applyFilters();
        });
      }
    } catch (e) {
      debugPrint('Error load requests: $e');
    }
  }

  /// Menyamakan bentuk data cuti dan izin/sakit
  Map<String, dynamic> _normalize(
    Map<String, dynamic> r,
    _RequestSource source,
  ) {
    try {
      final startDateStr = r['start_date']?.toString() ?? '';
      final endDateStr = r['end_date']?.toString() ?? '';
      final startDate = DateTime.tryParse(startDateStr.split(' ')[0]);
      final endDate = DateTime.tryParse(endDateStr.split(' ')[0]);

      String kind;
      String detailType;
      if (source == _RequestSource.cuti) {
        kind = 'Cuti';
        detailType = r['leave_type']?.toString() ?? 'Cuti';
      } else {
        // Tabel sick_leaves belum punya kolom jenis, jadi diberi label gabungan
        kind = 'Izin/Sakit';
        detailType = 'Izin/Sakit';
      }

      return {
        ...r,
        '_source': source,
        '_kind': kind,
        '_detailType': detailType,
        '_startDateParsed': startDate,
        '_endDateParsed': endDate,
        '_status': _computeStatus(startDate, endDate),
        '_monthCode': startDate != null
            ? startDate.month.toString().padLeft(2, '0')
            : '',
        '_year': startDate != null ? startDate.year.toString() : '',
      };
    } catch (_) {
      return {
        ...r,
        '_source': source,
        '_kind': source == _RequestSource.cuti ? 'Cuti' : 'Izin/Sakit',
        '_detailType': '-',
        '_status': '-',
        '_monthCode': '',
        '_year': '',
      };
    }
  }

  String _computeStatus(DateTime? start, DateTime? end) {
    final now = DateTime.now();
    if (start == null || end == null) return '-';
    if (now.isBefore(start)) return 'Akan Datang';
    if (now.isAfter(end)) return 'Selesai';
    return 'Sedang Berlangsung';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Sedang Berlangsung':
        return const Color(0xFF15803D);
      case 'Akan Datang':
        return const Color(0xFF4338CA);
      case 'Selesai':
        return const Color(0xFF475569);
      default:
        return AppTheme.textSecondary;
    }
  }

  Color _statusBgColor(String status) {
    switch (status) {
      case 'Sedang Berlangsung':
        return const Color(0xFFDCFCE7);
      case 'Akan Datang':
        return const Color(0xFFEEF2FF);
      case 'Selesai':
        return const Color(0xFFF1F5F9);
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  Color _kindColor(String kind) {
    switch (kind) {
      case 'Cuti':
        return const Color(0xFF0369A1);
      case 'Izin/Sakit':
        return const Color(0xFFB45309);
      default:
        return AppTheme.textSecondary;
    }
  }

  Color _kindBgColor(String kind) {
    switch (kind) {
      case 'Cuti':
        return const Color(0xFFE0F2FE);
      case 'Izin/Sakit':
        return const Color(0xFFFEF3C7);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  void _applyFilters() {
    final List<Map<String, dynamic>> result = [];
    for (final item in _allData) {
      if (_filterEmployeeId != 'Semua' &&
          item['user_id']?.toString() != _filterEmployeeId) {
        continue;
      }
      if (_filterKind != 'Semua' && item['_kind']?.toString() != _filterKind) {
        continue;
      }
      if (_filterMonth != 'Semua' && item['_monthCode'] != _filterMonth) {
        continue;
      }
      if (_filterYear != 'Semua' && item['_year'] != _filterYear) {
        continue;
      }
      result.add(Map.from(item));
    }
    setState(() {
      _filteredList
        ..clear()
        ..addAll(result);
    });
    _animController.forward(from: 0.0);
  }

  int get _activeFilterCount {
    int c = 0;
    if (_filterEmployeeId != 'Semua') c++;
    if (_filterKind != 'Semua') c++;
    if (_filterMonth != 'Semua') c++;
    if (_filterYear != 'Semua') c++;
    return c;
  }

  // --- Detail Sheet (dipisah: cuti tanpa lampiran, izin/sakit dengan lampiran) ---
  void _showDetailSheet(Map<String, dynamic> record) {
    HapticFeedback.selectionClick();
    final isSick = record['_source'] == _RequestSource.izin;
    final userName = record['user_name']?.toString() ?? '-';
    final userRole = record['user_role']?.toString() ?? 'Staff';
    final kind = record['_kind']?.toString() ?? '-';
    final detailType = record['_detailType']?.toString() ?? '-';
    final status = record['_status']?.toString() ?? '-';
    final startDate = record['_startDateParsed'] as DateTime?;
    final endDate = record['_endDateParsed'] as DateTime?;
    final reason = record['reason']?.toString() ?? '';
    final createdAtRaw = record['created_at']?.toString() ?? '';
    final createdAt = createdAtRaw.isNotEmpty
        ? DateTime.tryParse(createdAtRaw)
        : null;

    final durationDays = (startDate != null && endDate != null)
        ? endDate.difference(startDate).inDays + 1
        : null;

    final statusColor = _statusColor(status);
    final statusBg = _statusBgColor(status);
    final kindColor = _kindColor(kind);
    final kindBg = _kindBgColor(kind);

    final hasAttachment = record['has_attachment'] == true;
    final attachmentName = record['attachment_name']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              16,
              24,
              MediaQuery.of(ctx).padding.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Header: avatar, nama, role
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppTheme.primaryColor.withValues(
                        alpha: 0.1,
                      ),
                      child: Text(
                        userName.isNotEmpty ? userName[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            userRole,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Badge jenis & status
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: kindBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        kind,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: kindColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Detail data: cuti dan izin/sakit punya baris yang berbeda
                _detailSection([
                  _detailRow(
                    Icons.badge_outlined,
                    'ID Pengajuan',
                    record['id']?.toString() ?? '-',
                  ),
                  if (!isSick)
                    _detailRow(
                      Icons.category_outlined,
                      'Jenis Cuti',
                      detailType,
                    ),
                  _detailRow(
                    Icons.event_available_rounded,
                    'Tanggal Mulai',
                    startDate != null
                        ? DateFormat(
                            'EEEE, dd MMMM yyyy',
                            'id_ID',
                          ).format(startDate)
                        : '-',
                  ),
                  _detailRow(
                    Icons.event_busy_rounded,
                    'Tanggal Selesai',
                    endDate != null
                        ? DateFormat(
                            'EEEE, dd MMMM yyyy',
                            'id_ID',
                          ).format(endDate)
                        : '-',
                  ),
                  _detailRow(
                    Icons.timelapse_rounded,
                    'Durasi',
                    durationDays != null ? '$durationDays hari' : '-',
                  ),
                  _detailRow(
                    Icons.schedule_rounded,
                    'Diajukan Pada',
                    createdAt != null
                        ? DateFormat(
                            'dd MMM yyyy, HH:mm',
                            'id_ID',
                          ).format(createdAt)
                        : '-',
                  ),
                ]),
                const SizedBox(height: 14),

                // Alasan
                const Text(
                  'Alasan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    reason.isNotEmpty
                        ? reason
                        : 'Tidak ada alasan dicantumkan.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: reason.isNotEmpty
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                      fontStyle: reason.isNotEmpty
                          ? FontStyle.normal
                          : FontStyle.italic,
                    ),
                  ),
                ),

                // Lampiran: hanya untuk izin/sakit
                if (isSick) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Lampiran',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          hasAttachment
                              ? Icons.attach_file_rounded
                              : Icons.block_rounded,
                          size: 18,
                          color: hasAttachment
                              ? AppTheme.primaryColor
                              : AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            hasAttachment
                                ? (attachmentName.isNotEmpty
                                      ? attachmentName
                                      : 'Ada lampiran')
                                : 'Tidak ada lampiran',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: hasAttachment
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasAttachment)
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openAttachment(record);
                            },
                            child: const Text(
                              'Lihat',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),

                // Aksi
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Tutup'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showDeleteConfirm(record);
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Hapus',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: AppTheme.errorColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailSection(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1)
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
          ],
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: 10),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- Lampiran ---
  Future<void> _openAttachment(Map<String, dynamic> record) async {
    final id = int.tryParse(record['id'].toString());
    if (id == null) return;

    final att = await AdminDatabaseService().getSickLeaveAttachment(id);
    if (!mounted) return;
    if (att == null) {
      CustomSnackbar.error(context, 'Lampiran tidak ditemukan');
      return;
    }

    final bytes = att['bytes'] as Uint8List?;
    final mime = att['mime']?.toString() ?? '';
    final name = att['name']?.toString() ?? 'Lampiran';

    if (bytes == null || bytes.isEmpty) {
      CustomSnackbar.error(context, 'Isi lampiran kosong');
      return;
    }

    // Gambar: tampilkan langsung di dalam aplikasi
    if (mime.startsWith('image/')) {
      await _showImageDialog(bytes, name);
      return;
    }

    // PDF dan file lain: simpan sementara lalu buka dengan aplikasi terkait
    await _openFileExternally(bytes, name);
  }

  Future<void> _showImageDialog(Uint8List bytes, String name) async {
    await showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: InteractiveViewer(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Tutup',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openFileExternally(Uint8List bytes, String name) async {
    try {
      final dir = await getTemporaryDirectory();
      final safeName = name.replaceAll(RegExp(r'[^\w\.\-]'), '_');
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(bytes, flush: true);

      final savedPath = await FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(sourceFilePath: file.path),
      );

      if (!mounted) return;
      if (savedPath != null) {
        CustomSnackbar.success(context, 'Lampiran berhasil disimpan');
      }
    } catch (e) {
      debugPrint('Error menyimpan lampiran: $e');
      if (mounted) {
        CustomSnackbar.error(context, 'Gagal menyimpan lampiran');
      }
    }
  }

  // --- Delete Action ---
  Future<void> _showDeleteConfirm(Map<String, dynamic> record) async {
    final kind = record['_kind']?.toString() ?? 'pengajuan';
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_forever_rounded,
                  color: AppTheme.errorColor,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Hapus Pengajuan $kind',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Yakin ingin menghapus pengajuan $kind milik ${record['user_name']}?\nTindakan ini akan dicatat ke audit log.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: AppTheme.errorColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Ya, Hapus',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (confirmed == true) {
      final currentAdmin = DatabaseService().getCurrentUser();
      final adminId = currentAdmin?['id'] as int? ?? 1;
      final requestId = int.parse(record['id'].toString());

      final bool ok;
      if (record['_source'] == _RequestSource.cuti) {
        ok = await AdminDatabaseService().deleteLeaveRequest(
          requestId: requestId,
          deletedByUserId: adminId,
        );
      } else {
        ok = await AdminDatabaseService().deleteSickLeaveRequest(
          requestId: requestId,
          deletedByUserId: adminId,
        );
      }

      if (!mounted) return;
      if (ok) {
        CustomSnackbar.success(context, 'Pengajuan $kind berhasil dihapus');
        _loadAllRequests();
      } else {
        CustomSnackbar.error(context, 'Gagal menghapus pengajuan $kind');
      }
    }
  }

  // --- Export ---
  Future<void> _handleExport(BuildContext ctx, {required bool isPdf}) async {
    final currentAdmin = DatabaseService().getCurrentUser();
    final adminName = currentAdmin?['name']?.toString() ?? 'Admin';

    final exportRows = _filteredList.map((e) {
      return {
        'user_name': e['user_name'] ?? '',
        'user_role': e['user_role'] ?? '',
        'leave_type': e['_kind'] ?? '',
        'start_date': e['start_date'] ?? '',
        'end_date': e['end_date'] ?? '',
        'reason': e['reason'] ?? '',
        'status': e['_status'] ?? '',
      };
    }).toList();

    if (isPdf) {
      await AdminExportService().exportAllLeavesPdf(
        ctx,
        exportRows,
        adminName,
        (Map<String, dynamic> r) => r['status'] ?? '-',
      );
    } else {
      await AdminExportService().exportAllLeavesCsv(
        ctx,
        exportRows,
        adminName,
        (Map<String, dynamic> r) => r['status'] ?? '-',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _filteredList.length;
    final upcoming = _filteredList
        .where((d) => d['_status'] == 'Akan Datang')
        .length;
    final active = _filteredList
        .where((d) => d['_status'] == 'Sedang Berlangsung')
        .length;
    final finished = _filteredList
        .where((d) => d['_status'] == 'Selesai')
        .length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFDCE4EC),
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverAppBar(
                expandedHeight: 170,
                floating: false,
                pinned: true,
                backgroundColor: AppTheme.primaryColor,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(28),
                  ),
                ),
                leading: Navigator.canPop(context)
                    ? IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(context),
                      )
                    : null,
                title: const Text(
                  'Kelola Izin, Sakit & Cuti',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                actions: [
                  Theme(
                    data: Theme.of(context).copyWith(
                      iconTheme: const IconThemeData(color: Colors.white),
                    ),
                    child: ExportMenuButton(
                      onPdf: (ctx) => _handleExport(ctx, isPdf: true),
                      onCsv: (ctx) => _handleExport(ctx, isPdf: false),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Padding(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      MediaQuery.of(context).padding.top + 50,
                      18,
                      16,
                    ),
                    child: _statsRow(
                      total: total,
                      upcoming: upcoming,
                      active: active,
                      finished: finished,
                    ),
                  ),
                ),
              ),
            ];
          },
          body: RefreshIndicator(
            color: AppTheme.primaryColor,
            onRefresh: _loadInitialData,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: [
                // Filter Toggle Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 16,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Panel Filter Admin',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        if (_activeFilterCount > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$_activeFilterCount',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    TextButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() => _isFilterVisible = !_isFilterVisible);
                      },
                      icon: Icon(
                        _isFilterVisible
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 16,
                        color: AppTheme.primaryColor,
                      ),
                      label: Text(
                        _isFilterVisible ? 'Sembunyikan' : 'Tampilkan',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Collapsible Filter Card
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOutCubic,
                  child: _isFilterVisible
                      ? _buildFilterCard()
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 14),

                // Data Header
                Row(
                  children: [
                    Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Semua Pengajuan ($total)',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'Ketuk kartu untuk detail',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_filteredList.isEmpty)
                  _buildEmptyState()
                else
                  ..._filteredList.map((record) => _buildLeaveCard(record)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statsRow({
    required int total,
    required int upcoming,
    required int active,
    required int finished,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.accentColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statItem('Total', '$total', Colors.white),
          _statItem('Akan Datang', '$upcoming', const Color(0xFF4338CA)),
          _statItem('Aktif', '$active', const Color(0xFF15803D)),
          _statItem('Selesai', '$finished', const Color(0xFF475569)),
        ],
      ),
    );
  }

  Widget _statItem(String label, String count, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Karyawan Filter
          const Text(
            'Karyawan',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _filterEmployeeId,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: 'Semua',
                    child: Text('Semua Karyawan'),
                  ),
                  ..._employees.map(
                    (e) => DropdownMenuItem<String>(
                      value: e['id'].toString(),
                      child: Text('${e['name']} (${e['role']})'),
                    ),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _filterEmployeeId = v;
                      _applyFilters();
                    });
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Baris: Jenis, Bulan, Tahun
          Row(
            children: [
              // Jenis Pengajuan (Cuti / Izin/Sakit)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Jenis',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _filterKind,
                          isExpanded: true,
                          items: _kindOptions
                              .map(
                                (t) =>
                                    DropdownMenuItem(value: t, child: Text(t)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _filterKind = v;
                                _applyFilters();
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Bulan
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bulan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _filterMonth,
                          isExpanded: true,
                          items: [
                            const DropdownMenuItem(
                              value: 'Semua',
                              child: Text('Semua'),
                            ),
                            ..._monthItems.map(
                              (m) => DropdownMenuItem(
                                value: m['code'],
                                child: Text(m['short']!),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _filterMonth = v;
                                _applyFilters();
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Tahun
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tahun',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildYearDropdown(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildYearDropdown() {
    final years = <String>{'Semua'};
    for (final e in _allData) {
      final y = e['_year']?.toString() ?? '';
      if (y.isNotEmpty) years.add(y);
    }
    final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _filterYear,
          isExpanded: true,
          items: sortedYears
              .map((y) => DropdownMenuItem(value: y, child: Text(y)))
              .toList(),
          onChanged: (v) {
            if (v != null) {
              setState(() {
                _filterYear = v;
                _applyFilters();
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildLeaveCard(Map<String, dynamic> record) {
    final userName = record['user_name']?.toString() ?? '-';
    final userRole = record['user_role']?.toString() ?? 'Staff';
    final kind = record['_kind']?.toString() ?? '-';
    final startDate = record['_startDateParsed'] as DateTime?;
    final endDate = record['_endDateParsed'] as DateTime?;
    final reason = record['reason']?.toString() ?? '';
    final status = record['_status']?.toString() ?? '-';

    final statusColor = _statusColor(status);
    final statusBg = _statusBgColor(status);
    final kindColor = _kindColor(kind);
    final kindBg = _kindBgColor(kind);

    return GestureDetector(
      onTap: () => _showDetailSheet(record),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFCBD5E1)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Avatar, Name, Role, Badge Status
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppTheme.primaryColor.withValues(
                      alpha: 0.1,
                    ),
                    child: Text(
                      userName.isNotEmpty ? userName[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: kindBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                kind,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: kindColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                userRole,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFF1F5F9)),

            // Body: Dates & Reason
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          startDate != null && endDate != null
                              ? '${DateFormat('dd MMM yyyy', 'id_ID').format(startDate)} — ${DateFormat('dd MMM yyyy', 'id_ID').format(endDate)}'
                              : '-',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (reason.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.description_outlined,
                          size: 14,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            reason,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFF1F5F9)),

            // Footer: Delete only
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _showDeleteConfirm(record),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 15,
                      color: AppTheme.errorColor,
                    ),
                    label: const Text(
                      'Hapus',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.errorColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          const Icon(Icons.inbox_rounded, size: 42, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          const Text(
            'Tidak ada data izin, sakit, atau cuti sesuai filter.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _filterEmployeeId = 'Semua';
                _filterKind = 'Semua';
                _filterMonth = 'Semua';
                _filterYear = 'Semua';
                _applyFilters();
              });
            },
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Reset Filter'),
          ),
        ],
      ),
    );
  }
}
