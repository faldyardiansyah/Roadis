import 'dart:io';

import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:photo_view/photo_view.dart';

import 'package:roadis/core/detection/models/report_photo_analysis.dart';
import 'package:roadis/core/detection/services/report_photo_analyzer.dart';
import 'package:roadis/core/laporan/models/laporan_model.dart';
import 'package:roadis/core/laporan/models/wilayah_model.dart';
import 'package:roadis/modules/camera/controllers/report_form_controller.dart';
import 'package:roadis/utils/app_colors.dart';
import 'package:roadis/utils/widgets/batik_patern.dart';
import 'package:roadis/utils/widgets/show_snackbar.dart';

import '../presentation/report_succes_screen.dart';

enum _Authority { pusat, provinsi, kabupaten, desa, unknown }

class ReportFormScreen extends StatefulWidget {
  final ReportPhotoAnalysis photoAnalysis;
  final ReportPhotoAnalyzer analyzer;
  final Position? position;
  final bool locationPermissionDeniedForever;
  final List<WilayahModel> wilayahList;

  const ReportFormScreen({
    super.key,
    required this.photoAnalysis,
    required this.analyzer,
    required this.position,
    required this.wilayahList,
    this.locationPermissionDeniedForever = false,
  });

  @override
  State<ReportFormScreen> createState() => _ReportFormScreenState();
}

class _ReportFormScreenState extends State<ReportFormScreen> {
  static const _indramayuMapCenter = LatLng(-6.4731, 108.3039);
  final _formKey = GlobalKey<FormState>();

  late final ReportFormController _controller;
  late final String _controllerTag;
  ReportAiEngine? _engineInProgress;
  bool get _isSwitchingDetection => _engineInProgress != null;

  static const Color _primary = AppColors.primaryColor;
  static const Color _dark = AppColors.darkTextColor;
  static const Color _muted = AppColors.greyColor;
  static const Color _line = Color(0xFFE5EDF4);
  static const Color _fieldFill = Color(0xFFF5F9FC);
  static const Color _ok = Color(0xFF168B68);
  static const Color _warn = Color(0xFFD58B25);
  static const Color _danger = Color(0xFFDC5656);
  static const Color _info = Color(0xFF168BCE);
  static const Color _softBlue = Color(0xFFEAF6FD);

  static const _pusatTypes = {
    'nasional',
    'trunk',
    'trunk_link',
    'motorway',
    'motorway_link',
  };

  static const _provinsiTypes = {'provinsi', 'primary', 'primary_link'};

  static const _desaTypes = {
    'desa',
    'residential',
    'living_street',
    'unclassified',
    'service',
    'track',
    'path',
    'road',
  };

  static const _kabupatenTypes = {
    'kabupaten',
    'secondary',
    'secondary_link',
    'tertiary',
    'tertiary_link',
  };

  @override
  void initState() {
    super.initState();

    _controllerTag = 'report_form_${DateTime.now().microsecondsSinceEpoch}';
    _controller = Get.put(ReportFormController(), tag: _controllerTag);

    _controller.initialize(
      photoAnalysis: widget.photoAnalysis,
      position: widget.position,
      wilayahList: widget.wilayahList,
      getFallbackPhotoBytes: () =>
          widget.analyzer.cachedBytesFor(_controller.photoAnalysis),
    );
  }

  @override
  void dispose() {
    Get.delete<ReportFormController>(tag: _controllerTag);
    super.dispose();
  }

  Future<void> _selectEngine(ReportAiEngine requested) async {
    if (_isSwitchingDetection || _controller.isSubmitting.value) return;
    final current = _controller.photoAnalysis;
    if (current.requestedEngine == requested && !current.fallbackUsed) return;

    setState(() => _engineInProgress = requested);
    try {
      final analysis = await widget.analyzer.analyze(
        requested,
        onAttempt: (engine) {
          if (mounted) setState(() => _engineInProgress = engine);
        },
      );
      if (mounted) _controller.setPhotoAnalysis(analysis);
    } finally {
      if (mounted) setState(() => _engineInProgress = null);
    }
  }

  ImageProvider _currentImageProvider() {
    final path = _controller.photoAnalysis.image.path;
    final file = File(path);
    if (file.existsSync()) {
      return FileImage(file);
    }
    final cached = widget.analyzer.cachedBytesFor(_controller.photoAnalysis);
    if (cached != null) {
      return MemoryImage(cached);
    }
    return FileImage(file);
  }

  Widget _buildPhotoImage({required double height}) {
    final path = _controller.photoAnalysis.image.path;
    final file = File(path);
    final cached = widget.analyzer.cachedBytesFor(_controller.photoAnalysis);

    Widget fallbackWidget() {
      if (cached != null) {
        return Image.memory(
          cached,
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
        );
      }
      return Container(
        height: height,
        color: _line,
        alignment: Alignment.center,
        child: const Icon(Icons.image_not_supported_outlined, size: 38),
      );
    }

    if (!file.existsSync()) {
      return fallbackWidget();
    }

    return Image.file(
      file,
      key: ValueKey(path),
      width: double.infinity,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallbackWidget(),
    );
  }

  void _showPhotoPreview() {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: EdgeInsets.zero,
          child: Stack(
            children: [
              Positioned.fill(
                child: PhotoView(
                  imageProvider: _currentImageProvider(),
                  backgroundDecoration: const BoxDecoration(
                    color: Colors.black,
                  ),
                  minScale: PhotoViewComputedScale.contained,
                  initialScale: PhotoViewComputedScale.contained,
                  maxScale: PhotoViewComputedScale.covered * 3,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: Colors.white,
                        size: 45,
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                top: 35,
                right: 15,
                child: IconButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
              Positioned(
                bottom: 25,
                left: 0,
                right: 0,
                child: Text(
                  'Cubit foto untuk memperbesar',
                  textAlign: TextAlign.center,
                  style: _text(
                    12,
                    color: Colors.white,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _submitReport() async {
    if (_isSwitchingDetection) return;
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    try {
      final reportData = await _controller.submitReport();

      if (!mounted || reportData == null) return;

      HapticFeedback.mediumImpact();

      Get.off(() => ReportSuccessScreen(report: reportData));
    } catch (e) {
      if (!mounted) return;

      showAwesomeSnackbar(
        title: 'Laporan belum terkirim',
        message: e.toString().replaceFirst('Exception: ', ''),
        contentType: ContentType.failure,
      );
    }
  }

  _Authority _resolveAuthority(String jenis, String kewenangan) {
    bool has(String s) => kewenangan.contains(s);

    if (has('nasional') ||
        has('pusat') ||
        has('pupr') ||
        _pusatTypes.contains(jenis)) {
      return _Authority.pusat;
    }

    if (has('provinsi') || has('jabar') || _provinsiTypes.contains(jenis)) {
      return _Authority.provinsi;
    }

    if (has('pemdes') || has('desa') || _desaTypes.contains(jenis)) {
      return _Authority.desa;
    }

    if (has('kabupaten') ||
        has('dinas pu') ||
        _kabupatenTypes.contains(jenis)) {
      return _Authority.kabupaten;
    }

    return _Authority.unknown;
  }

  String _authorityLabel(_Authority a) {
    switch (a) {
      case _Authority.pusat:
        return 'Pemerintah Pusat (Kementerian PU)';
      case _Authority.provinsi:
        return 'Pemerintah Provinsi Jawa Barat';
      case _Authority.kabupaten:
        return 'Pemerintah Kab. Indramayu';
      case _Authority.desa:
        return 'Pemerintah Desa';
      case _Authority.unknown:
        return 'Belum dapat dipastikan';
    }
  }

  String _authorityNote(_Authority a) {
    switch (a) {
      case _Authority.pusat:
        return 'Ruas ini kewenangan Pemerintah Pusat (Kementerian PU). '
            'Karena berada di Kabupaten Indramayu, laporanmu tetap diterima, '
            'diverifikasi, dan dikoordinasikan oleh Dinas PU Kab. Indramayu '
            'dan Superadmin.';
      case _Authority.provinsi:
        return 'Ruas ini kewenangan Pemerintah Provinsi Jawa Barat '
            '(Dinas Bina Marga). Laporan tetap diterima dan diteruskan oleh '
            'Dinas PU Kab. Indramayu dan Superadmin.';
      case _Authority.desa:
        return 'Ruas jalan lingkungan ini berada di bawah kewenangan teknis '
            'Pemerintah Desa setempat.';
      case _Authority.kabupaten:
        return 'Ruas ini dikelola Pemerintah Kabupaten Indramayu '
            '(Dinas PUPR Kab. Indramayu).';
      case _Authority.unknown:
        return 'Penanggung jawab ruas ini belum bisa dipastikan dari data '
            'peta. Laporanmu tetap akan ditinjau oleh Dinas PU Kab. Indramayu.';
    }
  }

  String _jenisJalanLabel(String jenis) {
    switch (jenis) {
      case 'residential':
        return 'Jalan permukiman';
      case 'living_street':
        return 'Jalan lingkungan';
      case 'primary':
      case 'primary_link':
        return 'Arteri utama';
      case 'secondary':
      case 'secondary_link':
        return 'Arteri sekunder';
      case 'tertiary':
      case 'tertiary_link':
        return 'Jalan penghubung';
      case 'motorway':
      case 'motorway_link':
        return 'Jalan bebas hambatan';
      case 'trunk':
      case 'trunk_link':
        return 'Jalan utama';
      case 'unclassified':
        return 'Jalan lokal';
      case 'service':
        return 'Jalan akses';
      case 'track':
        return 'Jalan akses lahan';
      case 'road':
        return 'Jenis belum diketahui';
      default:
        return jenis.isEmpty ? 'Belum diketahui' : jenis;
    }
  }

  static TextStyle _text(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _dark,
    double? height,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  TextStyle get _body => _text(12, color: _muted, height: 1.55);

  Widget _card({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(17),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: _line.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF315C78).withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionHeader(String title, {String? subtitle, Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _text(14, weight: FontWeight.w800)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: _body),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  Widget _chipButton({
    required String label,
    required VoidCallback? onPressed,
    Widget? icon,
    Color color = _info,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: icon ?? const SizedBox.shrink(),
      label: Text(
        label,
        style: _text(11, weight: FontWeight.w700, color: color),
      ),
      style: TextButton.styleFrom(
        foregroundColor: color,
        backgroundColor: color.withValues(alpha: 0.08),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _label(String text, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          text: text,
          style: _text(12, weight: FontWeight.w700),
          children: [
            if (required)
              TextSpan(
                text: ' *',
                style: _text(12, weight: FontWeight.w700, color: _danger),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    OutlineInputBorder border(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecoration(
      hintText: hint,
      hintStyle: _text(12, color: const Color(0xFF9AAEBC)),
      errorStyle: _text(11, color: _danger),
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(_line),
      enabledBorder: border(_line),
      focusedBorder: border(_primary, 1.5),
      errorBorder: border(_danger),
      focusedErrorBorder: border(_danger, 1.5),
    );
  }

  Widget _notice({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _text(12, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(message, style: _body),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 2, child: Text(label, style: _body)),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: _text(12, weight: FontWeight.w700, height: 1.4),
          ),
        ),
      ],
    );
  }

  List<Widget> _withDividers(List<Widget> rows) {
    final out = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        out.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 11),
            child: Divider(height: 1, color: _line),
          ),
        );
      }
      out.add(rows[i]);
    }
    return out;
  }

  Widget _buildDetectionOption({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required bool loading,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: selected ? _softBlue : Colors.white,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: loading || _isSwitchingDetection ? null : onTap,
          borderRadius: BorderRadius.circular(15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected ? _primary : _line,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: _primary, size: 23),
                    const Spacer(),
                    if (loading)
                      const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _primary,
                        ),
                      )
                    else
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: selected ? _primary : const Color(0xFFCBD5DF),
                        size: 19,
                      ),
                  ],
                ),
                const SizedBox(height: 11),
                Text(title, style: _text(13, weight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: _text(10, color: _muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (loading) ...[
                  const SizedBox(height: 7),
                  Text(
                    'Sedang menganalisis...',
                    style: _text(9, color: _primary, weight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetectionSelector() {
    return _card(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: _primary, size: 20),
              const SizedBox(width: 9),
              Text('Metode deteksi', style: _text(14, weight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Pilih teknologi yang ingin digunakan untuk menganalisis foto.',
            style: _body,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildDetectionOption(
                title: 'YOLO',
                subtitle: 'Deteksi model lokal',
                icon: Icons.center_focus_strong_rounded,
                selected:
                    _controller.photoAnalysis.requestedEngine ==
                    ReportAiEngine.yolo,
                loading: _engineInProgress == ReportAiEngine.yolo,
                onTap: () => _selectEngine(ReportAiEngine.yolo),
              ),
              const SizedBox(width: 10),
              _buildDetectionOption(
                title: 'Groq AI',
                subtitle: 'Analisis gambar',
                icon: Icons.psychology_alt_rounded,
                selected:
                    _controller.photoAnalysis.requestedEngine ==
                    ReportAiEngine.groq,
                loading: _engineInProgress == ReportAiEngine.groq,
                onTap: () => _selectEngine(ReportAiEngine.groq),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto() {
    final now = _controller.waktu;
    String two(int n) => n.toString().padLeft(2, '0');

    final stamp =
        '${two(now.day)}/${two(now.month)}/${now.year} • ${two(now.hour)}:${two(now.minute)} WIB';

    return ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: Stack(
        children: [
          GestureDetector(
            onTap: _showPhotoPreview,
            child: _buildPhotoImage(height: 225),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xDD172B3A),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.zoom_in_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Perbesar',
                    style: _text(
                      10,
                      color: Colors.white,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xDD172B3A),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    stamp,
                    style: _text(
                      10,
                      color: Colors.white,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase().trim()) {
      case 'berat':
        return const Color(0xFFDC2626);
      case 'sedang':
        return _warn;
      case 'ringan':
      default:
        return _ok;
    }
  }

  Widget _buildDetectionCard() {
    final analysis = _controller.photoAnalysis;
    final d = analysis.primary;
    final estimate = analysis.displaySeverityEstimate;
    final confidence = d?.confidence ?? 0.0;
    final strong = confidence >= 0.8;
    final barColor = strong ? _ok : _warn;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _softBlue,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.analytics_outlined,
                  color: _primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hasil deteksi',
                      style: _text(14, weight: FontWeight.w800),
                    ),
                    Text(
                      analysis.requestedEngine == null
                          ? 'Pengisian manual'
                          : 'Pilihan: ${analysis.requestedEngine!.label}',
                      style: _text(10, color: _muted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: _softBlue,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  analysis.provider?.label ?? 'Manual',
                  style: _text(9, weight: FontWeight.w800, color: _primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          if (analysis.bothEnginesFailed)
            _notice(
              icon: Icons.info_outline_rounded,
              color: _warn,
              title: 'Analisis foto belum berhasil',
              message: 'Kedua mesin gagal menganalisis foto. Kamu tetap bisa mengirim laporan dengan mengisi rincian secara manual.',
            )
          else ...[
            if (analysis.fallbackUsed) ...[
              Text(
                'Mesin pilihan gagal. Hasil berasal dari ${analysis.provider!.label}.',
                style: _body,
              ),
              const SizedBox(height: 10),
            ],
            if (d == null || !d.hasDamage)
              _notice(
                icon: Icons.info_outline_rounded,
                color: _warn,
                title: d?.displayName ?? 'Belum ada kerusakan terdeteksi',
                message: d?.description ?? 'Kamu tetap bisa memilih jenis kerusakan dan mengisi laporan secara manual.',
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: _softBlue,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.warning_amber_rounded,
                      color: _primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.displayName,
                          style: _text(17, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text('Jenis kerusakan terdeteksi', style: _body),
                        const SizedBox(height: 6),
                        if (estimate == null)
                          Text(
                            'Estimasi keparahan AI belum tersedia',
                            style: _text(
                              10.5,
                              weight: FontWeight.w700,
                              color: _muted,
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _severityColor(estimate)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _severityColor(estimate)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.speed_rounded,
                                  size: 13,
                                  color: _severityColor(estimate),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Keparahan: ${estimate.severityLabel}',
                                  style: _text(
                                    11,
                                    weight: FontWeight.w800,
                                    color: _severityColor(estimate),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${(confidence * 100).toStringAsFixed(1)}%',
                        style: _text(
                          21,
                          weight: FontWeight.w800,
                          color: barColor,
                        ),
                      ),
                      Text('Keyakinan', style: _text(9, color: _muted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: confidence,
                  minHeight: 7,
                  backgroundColor: _line,
                  color: barColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                strong
                    ? 'Tingkat keyakinan tinggi. Tetap periksa kembali hasil deteksi.'
                    : 'Tingkat keyakinan belum tinggi. Pastikan jenis kerusakan sesuai foto.',
                style: _body,
              ),
              if (d.description case final description?) ...[
                const SizedBox(height: 8),
                Text(description, style: _body),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildWilayahField() {
    return Obx(() {
      final c = _controller;
      final empty = c.wilayahList.isEmpty;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Wilayah', required: true),
          DropdownButtonFormField<int>(
            value: c.wilayahList.any((w) => w.id == c.selectedWilayahId.value)
                ? c.selectedWilayahId.value
                : null,
            isExpanded: true,
            decoration: _inputDecoration('Pilih wilayah'),
            items: c.wilayahList
                .map(
                  (w) => DropdownMenuItem<int>(
                    value: w.id,
                    child: Text(
                      w.nama,
                      overflow: TextOverflow.ellipsis,
                      style: _text(12),
                    ),
                  ),
                )
                .toList(),
            onChanged: c.selectWilayah,
            validator: (value) =>
                value == null ? 'Pilih wilayah laporan' : null,
          ),
          const SizedBox(height: 6),
          Text(
            empty
                ? 'Daftar wilayah belum termuat. Kembali ke kamera dan coba lagi.'
                : 'Pilih wilayah tempat kerusakan berada.',
            style: _body.copyWith(color: empty ? _warn : _muted),
          ),
        ],
      );
    });
  }

  Widget _buildTypeField() {
    return Obx(() {
      final c = _controller;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Jenis kerusakan', required: true),
          DropdownButtonFormField<String>(
            value: c.jenisKerusakan.contains(c.selectedType.value)
                ? c.selectedType.value
                : null,
            isExpanded: true,
            decoration: _inputDecoration('Pilih jenis kerusakan'),
            items: c.jenisKerusakan
                .map(
                  (type) => DropdownMenuItem<String>(
                    value: type,
                    child: Text(type, style: _text(12)),
                  ),
                )
                .toList(),
            onChanged: (value) => c.selectedType.value = value,
            validator: (value) => (value == null || value.isEmpty)
                ? 'Pilih jenis kerusakan'
                : null,
          ),
        ],
      );
    });
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hint,
    required String? Function(String?) validator,
    int minLines = 1,
    int maxLines = 1,
    TextInputAction action = TextInputAction.next,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label, required: true),
        TextFormField(
          controller: controller,
          minLines: minLines,
          maxLines: maxLines,
          textInputAction: action,
          textCapitalization: TextCapitalization.sentences,
          style: _text(12),
          decoration: _inputDecoration(hint),
          validator: validator,
        ),
      ],
    );
  }

  Widget _buildFormCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            'Informasi laporan',
            subtitle: 'Lengkapi detail kerusakan yang ditemukan.',
          ),
          const SizedBox(height: 18),
          _buildWilayahField(),
          const SizedBox(height: 16),
          _buildTypeField(),
          const SizedBox(height: 16),
          _buildTextField(
            label: 'Judul',
            controller: _controller.judulController,
            hint: 'Contoh: Lubang besar di depan pasar',
            validator: (value) {
              final v = value?.trim() ?? '';
              if (v.isEmpty) return 'Judul wajib diisi';
              if (v.length < 5) return 'Judul minimal 5 karakter';
              return null;
            },
          ),
          const SizedBox(height: 16),
          _buildTextField(
            label: 'Deskripsi',
            controller: _controller.deskripsiController,
            hint: 'Ceritakan kondisi kerusakan dan patokan lokasinya',
            minLines: 3,
            maxLines: 5,
            action: TextInputAction.newline,
            validator: (value) {
              final v = value?.trim() ?? '';
              if (v.isEmpty) return 'Deskripsi wajib diisi';
              if (v.length < 10) return 'Deskripsi minimal 10 karakter';
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMapCard() {
    return Obx(() {
      final c = _controller;
      final gps = c.gpsPoint;
      final picked = c.pickedPoint.value;
      final distance = gps != null && picked != null
          ? const Distance().distance(gps, picked)
          : null;
      final maxShift = ReportFormController.maxShiftMeters.toStringAsFixed(0);

      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              'Titik lokasi laporan',
              subtitle: gps == null
                  ? 'Pilih wilayah lalu ketuk peta untuk menandai lokasi kerusakan.'
                  : 'Geser pin pada peta. Maksimal $maxShift m dari titik GPS.',
              trailing: gps == null
                  ? null
                  : _chipButton(
                      label: 'Ke GPS',
                      onPressed: c.resetPoint,
                      icon: const Icon(Icons.my_location, size: 14),
                      color: _primary,
                    ),
            ),
            if (widget.locationPermissionDeniedForever)
              TextButton(
                onPressed: Geolocator.openAppSettings,
                child: const Text(
                  'Izin lokasi ditolak permanen. Buka Pengaturan untuk mengaktifkan GPS.',
                ),
              ),
            const SizedBox(height: 14),
            Container(
              height: 235,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: _line),
              ),
              child: FlutterMap(
                mapController: c.mapController,
                options: MapOptions(
                  initialCenter: gps ?? _indramayuMapCenter,
                  initialZoom: gps == null ? 12 : 18,
                  onTap: (tapPosition, point) => c.onMapTap(point),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.roadis.app',
                  ),
                  if (gps != null) CircleLayer(
                    circles: [
                      CircleMarker(
                        point: gps,
                        radius: ReportFormController.maxShiftMeters,
                        useRadiusInMeter: true,
                        color: _primary.withValues(alpha: 0.12),
                        borderColor: _primary.withValues(alpha: 0.65),
                        borderStrokeWidth: 1.5,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      if (gps != null) Marker(
                        point: gps,
                        width: 34,
                        height: 34,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: _primary, width: 2),
                          ),
                          child: const Icon(
                            Icons.my_location,
                            color: _primary,
                            size: 17,
                          ),
                        ),
                      ),
                      if (picked != null) Marker(
                        point: picked,
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          color: _danger,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
                  RichAttributionWidget(
                    attributions: [
                      TextSourceAttribution('OpenStreetMap contributors'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: _primary,
                  size: 17,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    picked == null
                        ? 'Titik laporan belum dipilih'
                        : '${picked.latitude.toStringAsFixed(6)}, ${picked.longitude.toStringAsFixed(6)}',
                    style: _text(10, weight: FontWeight.w600),
                  ),
                ),
                if (distance != null)
                  Text('${distance.toStringAsFixed(1)} m dari GPS', style: _body),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildRoadCard() {
    return Obx(() {
      final c = _controller;
      final checking = c.isCheckingRoad.value;
      final point = c.pickedPoint.value;
      final error = c.roadCheckError.value;
      final detected = c.roadDetected.value;

      final jenis = (c.jenisJalanOSM.value ?? '').toLowerCase().trim();
      final kewenangan = (c.kewenanganOSM.value ?? '').toLowerCase().trim();
      final nama = (c.namaJalanOSM.value ?? '').trim();
      final jarak = c.jarakJalanOSM.value;
      final authority = _resolveAuthority(jenis, kewenangan);

      Widget body;

      if (checking) {
        body = Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: _primary),
            ),
            const SizedBox(width: 12),
            Text('Memeriksa jalan di sekitar pin...', style: _body),
          ],
        );
      } else if (error != null) {
        body = _notice(
          icon: Icons.cloud_off_outlined,
          color: _warn,
          title: 'Pemeriksaan belum selesai',
          message: error,
        );
      } else if (detected == false) {
        body = _notice(
          icon: Icons.wrong_location_outlined,
          color: const Color(0xFF64748B),
          title: 'Jalan tidak ditemukan',
          message:
              c.penjelasanKewenangan.value ??
              'Geser pin lebih dekat ke badan jalan, lalu periksa ulang.',
        );
      } else if (detected == true) {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._withDividers([
              _infoRow('Nama jalan', nama.isEmpty ? 'Belum tersedia' : nama),
              _infoRow('Jenis jalan', _jenisJalanLabel(jenis)),
              _infoRow('Penanggung jawab', _authorityLabel(authority)),
              if (jarak != null)
                _infoRow('Jarak pin ke jalan', '${jarak.toStringAsFixed(1)} m'),
            ]),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: _fieldFill,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: _line),
              ),
              child: Text(_authorityNote(authority), style: _body),
            ),
          ],
        );
      } else {
        body = _notice(
          icon: Icons.help_outline,
          color: const Color(0xFF64748B),
          title: 'Belum diperiksa',
          message: point == null
              ? 'Pilih titik laporan pada peta terlebih dahulu.'
              : 'Ketuk "Periksa ulang" untuk memeriksa jalan di pin.',
        );
      }

      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              'Informasi ruas jalan',
              subtitle: 'Data jalan berdasarkan OpenStreetMap.',
              trailing: _chipButton(
                label: 'Periksa ulang',
                onPressed: checking || point == null
                    ? null
                    : () => c.checkRoad(point),
                icon: const Icon(Icons.refresh_rounded, size: 15),
                color: _primary,
              ),
            ),
            const SizedBox(height: 14),
            body,
          ],
        ),
      );
    });
  }

  Widget _buildSubmitBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _line)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF315C78).withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Obx(() {
          final loading = _controller.isSubmitting.value;

          return SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: loading || _isSwitchingDetection
                  ? null
                  : _submitReport,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                disabledBackgroundColor: _primary.withValues(alpha: 0.5),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.send_rounded, size: 18),
                        const SizedBox(width: 10),
                        Text(
                          'Kirim laporan',
                          style: _text(
                            14,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 7),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCurvedHeader(double topInset) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryColor, AppColors.midnightBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryColor.withAlpha(61),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        child: Stack(
          children: [
            Positioned.fill(
              child: BatikPattern(
                color: Colors.white,
                opacity: 0.12,
                scale: 2.4,
                fadeOut: true,
              ),
            ),
            Positioned(
              top: -8,
              right: -15,
              width: 250,
              height: 230,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.28,
                  child: Image.asset(
                    'assets/images/burung_batik.png',
                    fit: BoxFit.contain,
                    alignment: Alignment.topRight,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 20),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Get.back(),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(51),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withAlpha(77),
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Form Detail Laporan',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Lengkapi informasi kerusakan jalan',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withAlpha(219),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(51),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withAlpha(77),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Draft',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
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

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FB),
        bottomNavigationBar: _buildSubmitBar(),
        body: Column(
          children: [
            _buildCurvedHeader(topInset),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 17, 16, 26),
                  children: [
                    _buildDetectionSelector(),
                    const SizedBox(height: 17),
                    _buildPhoto(),
                    const SizedBox(height: 14),
                    _buildDetectionCard(),
                    const SizedBox(height: 17),
                    _buildFormCard(),
                    const SizedBox(height: 17),
                    _buildMapCard(),
                    const SizedBox(height: 17),
                    _buildRoadCard(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
