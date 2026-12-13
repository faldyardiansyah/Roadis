import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:roadis/utils/app_colors.dart';

void showLoadingOverlay({String? message}) {
  // Hindari dialog ganda kalau dipanggil dua kali.
  if (Get.isDialogOpen ?? false) return;

  Get.dialog(
    PopScope(
      canPop: false,
      child: _LoadingOverlay(message: message),
    ),
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    useSafeArea: false,
    transitionDuration: const Duration(milliseconds: 280),
  );
}

/// Menutup loading.
void hideLoadingOverlay() {
  if (Get.isDialogOpen ?? false) Get.back();
}

class _LoadingOverlay extends StatelessWidget {
  final String? message;

  const _LoadingOverlay({this.message});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          return BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10 * t, sigmaY: 10 * t),
            child: Container(
              width: double.infinity,
              height: double.infinity,
              color: Colors.black.withValues(alpha: 0.28 * t),
              child: child,
            ),
          );
        },
        child: Center(
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 30,
              vertical: message == null ? 26 : 24,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.75),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryColor.withValues(alpha: 0.18),
                  blurRadius: 38,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _RoadisOrbitalLoader(),
                if (message != null) ...[
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
              .animate()
              .fadeIn(duration: 240.ms)
              .scale(
                begin: const Offset(0.88, 0.88),
                end: const Offset(1, 1),
                duration: 320.ms,
                curve: Curves.easeOutBack,
              ),
        ),
      ),
    );
  }
}

class _RoadisOrbitalLoader extends StatefulWidget {
  const _RoadisOrbitalLoader();

  @override
  State<_RoadisOrbitalLoader> createState() => _RoadisOrbitalLoaderState();
}

class _RoadisOrbitalLoaderState extends State<_RoadisOrbitalLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final pulse = 0.5 - 0.5 * math.cos(t * 2 * math.pi);
          final logoScale = 0.94 + (0.07 * pulse);
          final haloOpacity = 0.12 + (0.14 * pulse);

          return Stack(
            alignment: Alignment.center,
            children: [
              // Soft breathing halo behind the logo
              Transform.scale(
                scale: 0.92 + (0.10 * pulse),
                child: Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.primaryColor.withValues(alpha: haloOpacity),
                        const Color(0xFFF59E0B).withValues(alpha: haloOpacity * 0.6),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              // Subtle static track ring
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryColor.withValues(alpha: 0.10),
                    width: 3,
                  ),
                ),
              ),
              // Rotating modern gradient arc
              Transform.rotate(
                angle: t * 2 * math.pi,
                child: CustomPaint(
                  size: const Size(88, 88),
                  painter: _OrbitalArcPainter(),
                ),
              ),
              // Breathing ROADIS emblem
              Transform.scale(
                scale: logoScale,
                child: child,
              ),
            ],
          );
        },
        child: Container(
          width: 66,
          height: 66,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.deepNavy.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Image.asset(
            'assets/images/loading.png',
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

class _OrbitalArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (size.shortestSide - 3) / 2;

    final sweepGradient = SweepGradient(
      startAngle: 0,
      endAngle: math.pi * 1.45,
      colors: [
        Colors.transparent,
        AppColors.primaryColor.withValues(alpha: 0.45),
        AppColors.primaryColor,
        const Color(0xFFF59E0B),
      ],
      stops: const [0.0, 0.45, 0.82, 1.0],
    );

    final paint = Paint()
      ..shader = sweepGradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      0,
      math.pi * 1.45,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
