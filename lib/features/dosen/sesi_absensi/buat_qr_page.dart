import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../services/api_service.dart';
import '../../../shared/models/models.dart';
import '../rekap_kehadiran/daftar_kehadiran_page.dart';

class BuatQrPage extends StatefulWidget {
  /// Mata kuliah awal yang terpilih (bisa diganti dosen di halaman ini).
  final Course course;
  final List<Course> courses;
  const BuatQrPage({super.key, required this.course, required this.courses});
  @override
  State<BuatQrPage> createState() => _BuatQrPageState();
}

class _BuatQrPageState extends State<BuatQrPage> {
  static const _opsiDurasi = [900, 1800, 3600]; // detik

  Timer? _timer;
  Timer? _attendanceTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  late Course _course = widget.course;
  int _durasi = 900;
  int _sisa = 900;
  bool _aktif = false;
  bool _refreshing = false;
  String _token = '';
  int? _sessionId;
  Future<List<StudentAttendance>>? _attendance;

  String _labelDurasi(int d) {
    if (d < 60) return '$d detik';
    if (d % 3600 == 0) return '${d ~/ 3600} jam';
    return '${d ~/ 60} menit';
  }

  // ---------- aksi ----------

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  Future<void> _pilihMatkul() async {
    if (_aktif) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akhiri sesi dulu untuk mengganti mata kuliah'),
        ),
      );
      return;
    }
    final hasil = await showModalBottomSheet<Course>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (_) =>
          _PilihMatkulSheet(selected: _course, courses: widget.courses),
    );
    if (hasil != null && hasil.id != _course.id) {
      setState(() {
        _course = hasil;
      });
    }
  }

  Future<void> _mulai() async {
    try {
      final session = await ApiService.createAttendanceSession(
        _course.id,
        durationSeconds: _durasi,
      );
      if (!mounted) return;

      setState(() {
        _aktif = true;
        _sisa = _durasi;
        _token = session.qrToken;
        _sessionId = session.id;
        _attendance = ApiService.getSessionAttendances(session.id);
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _attendanceTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _refreshAttendance(),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal memulai sesi: $error')));
    }
  }

  void _tick() {
    if (_refreshing) return;
    if (_sisa <= 1) {
      _refreshQr();
      return;
    }
    if (mounted) setState(() => _sisa--);
  }

  Future<void> _refreshQr() async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    _refreshing = true;
    try {
      final session = await ApiService.createAttendanceSession(
        _course.id,
        durationSeconds: _durasi,
      );
      if (!mounted) return;
      setState(() {
        _sisa = _durasi;
        _token = session.qrToken;
        _sessionId = session.id;
        _attendance = ApiService.getSessionAttendances(session.id);
      });
    } catch (error) {
      _timer?.cancel();
      _attendanceTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _aktif = false;
        _token = '';
        _sessionId = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memperbarui QR: $error')));
    } finally {
      _refreshing = false;
    }
  }

  void _refreshAttendance() {
    final sessionId = _sessionId;
    if (!mounted || !_aktif || sessionId == null) return;
    setState(() {
      _attendance = ApiService.getSessionAttendances(sessionId);
    });
  }

  Future<void> _akhiri() async {
    final sessionId = _sessionId;
    _timer?.cancel();
    _attendanceTimer?.cancel();
    if (mounted) {
      setState(() {
        _aktif = false;
        _token = '';
        _sessionId = null;
        _attendance = null;
      });
    }
    if (sessionId != null) {
      try {
        await ApiService.endAttendanceSession(sessionId);
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengakhiri sesi: $error')),
        );
      }
    }
  }

  Future<bool> _konfirmasiAkhiri() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Akhiri sesi absensi?'),
        content: const Text(
          'QR tidak berlaku lagi dan mahasiswa tidak bisa absen setelah ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Akhiri',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    return ya ?? false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _attendanceTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  // ---------- tampilan ----------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_aktif,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final keluar = await _konfirmasiAkhiri();
        if (!keluar) return;
        if (!mounted) return;
        await _akhiri();
        if (!context.mounted) return;
        Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Buat QR Absensi')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            _kartuMatkul(),
            if (!_course.isToday && !_aktif) ...[
              const SizedBox(height: 10),
              _peringatanJadwal(),
            ],
            const SizedBox(height: 16),
            _kartuQr(),
            const SizedBox(height: 16),
            if (_aktif) _kartuKehadiran() else _pilihDurasi(),
            const SizedBox(height: 20),
            if (!_aktif)
              PrimaryButton(
                label: 'MULAI SESI ABSENSI',
                icon: Icons.play_arrow_rounded,
                onPressed: _mulai,
              )
            else ...[
              PrimaryButton(
                label: 'PANTAU KEHADIRAN',
                icon: Icons.groups_outlined,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DaftarKehadiranPage(course: _course),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'AKHIRI SESI',
                icon: Icons.stop_rounded,
                color: AppColors.danger,
                onPressed: () async {
                  if (await _konfirmasiAkhiri()) await _akhiri();
                },
              ),
            ],
            const SizedBox(height: 14),
            const Center(
              child: Text(
                'QR ditampilkan kepada mahasiswa untuk dipindai.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kartuMatkul() {
    final badge = courseBadge(_course);
    return AppCard(
      onTap: _pilihMatkul,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBox(icon: Icons.school),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mata Kuliah',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _course.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[badge, const SizedBox(width: 6)],
              Icon(
                _aktif ? Icons.lock_outline : Icons.unfold_more_rounded,
                color: Colors.grey,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoChip(Icons.today_outlined, tanggalPanjang(_now)),
              _InfoChip(Icons.access_time, jam(_now)),
              _InfoChip(Icons.calendar_today_outlined, _course.day),
              _InfoChip(Icons.schedule, _course.time),
              _InfoChip(Icons.meeting_room_outlined, _course.room),
              if (_course.kelas.isNotEmpty)
                _InfoChip(Icons.groups_outlined, _course.kelas),
            ],
          ),
        ],
      ),
    );
  }

  Widget _peringatanJadwal() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: AppColors.warnText, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Jadwal mata kuliah ini hari ${_course.day}, bukan hari ini.',
              style: const TextStyle(color: AppColors.warnText, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuQr() {
    final hampirHabis = _aktif && _sisa <= 10;
    return AppCard(
      radius: 25,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          StatusChip(
            label: _aktif ? '● SESI AKTIF' : 'SESI BELUM DIMULAI',
            color: _aktif ? AppColors.success : Colors.grey,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _aktif ? AppColors.success : AppColors.tint,
                width: 3,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: _aktif ? 1 : 0.12,
                  child: QrImageView(data: _token, size: 210),
                ),
                if (!_aktif)
                  const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline, color: Colors.grey, size: 30),
                      SizedBox(height: 6),
                      Text(
                        'QR aktif setelah\nsesi dimulai',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (_aktif) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'QR diperbarui dalam',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                Text(
                  menitDetik(_sisa),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: hampirHabis ? AppColors.danger : AppColors.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _sisa / _durasi,
                minHeight: 8,
                backgroundColor: AppColors.tint,
                color: hampirHabis ? AppColors.danger : AppColors.primary,
              ),
            ),
          ] else
            Text(
              'QR akan diperbarui otomatis tiap ${_labelDurasi(_durasi)}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _pilihDurasi() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Perbarui QR setiap',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            'Makin singkat, makin sulit QR dibagikan ke teman.',
            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final d in _opsiDurasi) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _durasi = d;
                      _sisa = d;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _durasi == d
                            ? AppColors.primary
                            : AppColors.tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _labelDurasi(d),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: _durasi == d
                              ? Colors.white
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
                if (d != _opsiDurasi.last) const SizedBox(width: 10),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _kartuKehadiran() {
    return FutureBuilder<List<StudentAttendance>>(
      future: _attendance,
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return AppCard(
          child: Row(
            children: [
              const IconBox(
                icon: Icons.groups_outlined,
                color: AppColors.success,
                size: 45,
                iconSize: 25,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kehadiran Masuk',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      snapshot.hasError
                          ? 'Gagal memuat data kehadiran'
                          : snapshot.connectionState == ConnectionState.waiting
                          ? 'Memuat data...'
                          : '$count mahasiswa sudah absen',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                '$count',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------- komponen kecil ----------

/// Badge "BERLANGSUNG" / "HARI INI" untuk sebuah mata kuliah (null jika bukan hari ini).
Widget? courseBadge(Course c) {
  if (c.isOngoing) {
    return const StatusChip(label: 'BERLANGSUNG', color: AppColors.success);
  }
  if (c.isToday) {
    return const StatusChip(label: 'HARI INI', color: AppColors.primary);
  }
  return null;
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoChip(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade600),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }
}

class _PilihMatkulSheet extends StatelessWidget {
  final Course selected;
  final List<Course> courses;
  const _PilihMatkulSheet({required this.selected, required this.courses});

  @override
  Widget build(BuildContext context) {
    // Mata kuliah hari ini ditaruh paling atas.
    final daftar = [...courses]
      ..sort((a, b) => (b.isToday ? 1 : 0).compareTo(a.isToday ? 1 : 0));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Pilih Mata Kuliah',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: daftar.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final c = daftar[i];
                  final dipilih = c.id == selected.id;
                  final badge = courseBadge(c);
                  return Material(
                    color: dipilih ? AppColors.tint : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.pop(context, c),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const IconBox(icon: Icons.school),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          c.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      if (badge != null) ...[
                                        const SizedBox(width: 6),
                                        badge,
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${c.day}, ${c.time}',
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${c.room}  •  ${c.kelas}',
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              dipilih
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: dipilih
                                  ? AppColors.primary
                                  : Colors.grey.shade400,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
