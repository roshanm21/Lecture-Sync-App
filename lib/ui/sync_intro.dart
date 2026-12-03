import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Draws a horizontal double helix with depth and bloom.
///
/// [phase] twists it, [reveal] draws it in from the left (0..1),
/// [intensity] scales the glow.
class HelixPainter extends CustomPainter {
  HelixPainter({
    required this.phase,
    this.reveal = 1,
    this.intensity = 1,
    this.turns = 2.5,
    this.color = Colors.white,
    this.glowColor = const Color(0xFFC4B0FF),
    this.thickness = 1,
    this.samples = 260,
  });

  final double phase;
  final double reveal;
  final double intensity;
  final double turns;
  final Color color;
  final Color glowColor;
  final double thickness;
  final int samples;

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal <= 0) return;
    final cy = size.height / 2;
    final amp = size.height * 0.30;
    final front = <Offset>[];
    final back = <Offset>[];
    final rungs = <Offset>[];

    final n = samples;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      if (t > reveal) break;
      final x = size.width * t;
      for (final p in (const [0.0, math.pi])) {
        final ang = 2 * math.pi * turns * t + phase + p;
        final y = cy + amp * math.sin(ang);
        (math.cos(ang) >= 0 ? front : back).add(Offset(x, y));
      }
      // ladder rungs where the strands are far apart
      if (i % (n ~/ 14) == 0) {
        final a = 2 * math.pi * turns * t + phase;
        final y1 = cy + amp * math.sin(a);
        final y2 = cy + amp * math.sin(a + math.pi);
        if ((y1 - y2).abs() > amp * 1.5) {
          rungs..add(Offset(x, y1))..add(Offset(x, y2));
        }
      }
    }

    final wf = size.height * 0.055 * thickness;
    final wb = size.height * 0.034 * thickness;

    Paint dot(Color c, double w, {double blur = 0}) {
      final p = Paint()
        ..color = c
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round;
      if (blur > 0) {
        p.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      }
      return p;
    }

    // bloom
    if (intensity > 0) {
      canvas.drawPoints(ui.PointMode.points, back,
          dot(glowColor.withOpacity(0.22 * intensity), wb * 3.4,
              blur: size.height * 0.05));
      canvas.drawPoints(ui.PointMode.points, front,
          dot(glowColor.withOpacity(0.38 * intensity), wf * 2.8,
              blur: size.height * 0.045));
      canvas.drawPoints(ui.PointMode.points, front,
          dot(color.withOpacity(0.50 * intensity), wf * 1.5,
              blur: size.height * 0.015));
    }

    // rungs then strands
    for (var i = 0; i + 1 < rungs.length; i += 2) {
      canvas.drawLine(rungs[i], rungs[i + 1],
          dot(glowColor.withOpacity(0.40), wb * 0.55));
    }
    canvas.drawPoints(
        ui.PointMode.points, back, dot(glowColor.withOpacity(0.55), wb));
    canvas.drawPoints(ui.PointMode.points, front, dot(color, wf));
  }

  @override
  bool shouldRepaint(covariant HelixPainter old) =>
      old.phase != phase ||
      old.reveal != reveal ||
      old.intensity != intensity ||
      old.color != color;
}

/// The microphone glyph from the app icon.
class MicPainter extends CustomPainter {
  MicPainter({this.color = Colors.white, this.opacity = 1});
  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width / 2;
    final p = Paint()..color = color.withOpacity(opacity);

    // capsule
    final w = s * 0.300;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - w / 2, s * 0.055, cx + w / 2, s * 0.560),
        Radius.circular(w / 2),
      ),
      p,
    );
    // holder
    final stroke = Paint()
      ..color = color.withOpacity(opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.055
      ..strokeCap = StrokeCap.round;
    final aw = s * 0.260;
    canvas.drawArc(
      Rect.fromLTRB(cx - aw, s * 0.390, cx + aw, s * 0.830),
      0, math.pi, false, stroke,
    );
    // stand
    final sw = s * 0.062;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - sw / 2, s * 0.700, cx + sw / 2, s * 0.930),
        Radius.circular(sw / 2),
      ),
      p,
    );
    // base
    final bw = s * 0.380, bh = s * 0.062;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - bw / 2, s * 0.925, cx + bw / 2, s * 0.925 + bh),
        Radius.circular(bh / 2),
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant MicPainter old) =>
      old.opacity != opacity || old.color != color;
}

/// Opening animation: the helix assembles and twists, the mic resolves in
/// front of it, then the name appears. Tap to skip.
class SyncIntro extends StatefulWidget {
  const SyncIntro({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SyncIntro> createState() => _SyncIntroState();
}

class _SyncIntroState extends State<SyncIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();

  bool _left = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });
  }

  void _finish() {
    if (_left) return;
    _left = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double a, double b, {Curve curve = Curves.easeOutCubic}) {
    final t = ((_c.value - a) / (b - a)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _finish,
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final reveal = _seg(0.00, 0.42);
            final micIn = _seg(0.26, 0.62);
            final nameIn = _seg(0.46, 0.76);
            final out = _seg(0.88, 1.00, curve: Curves.easeIn);
            // fast twist that eases into a slow drift: the "sync" settle
            final spin = Curves.easeOutCubic.transform(
                    (_c.value / 0.75).clamp(0.0, 1.0)) *
                7.2;

            return Opacity(
              opacity: 1 - out,
              child: Container(
                width: double.infinity,
                height: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF7656FF), Color(0xFF2B1570)],
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // helix band
                    Transform.scale(
                      scale: 1 + 0.06 * out,
                      child: SizedBox(
                        height: 220,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: HelixPainter(
                            phase: spin,
                            reveal: reveal,
                            intensity: 0.55 + 0.45 * micIn,
                            turns: 2.6,
                            thickness: 0.85,
                          ),
                        ),
                      ),
                    ),
                    // microphone resolving in front
                    Opacity(
                      opacity: micIn,
                      child: Transform.scale(
                        scale: 0.86 + 0.14 * micIn,
                        child: SizedBox(
                          width: 112,
                          height: 150,
                          child: CustomPaint(painter: MicPainter()),
                        ),
                      ),
                    ),
                    // wordmark
                    Positioned(
                      bottom: 118,
                      child: Opacity(
                        opacity: nameIn,
                        child: Transform.translate(
                          offset: Offset(0, 16 * (1 - nameIn)),
                          child: Column(
                            children: [
                              RichText(
                                text: const TextSpan(
                                  style: TextStyle(
                                    fontFamily: Retro.pixel,
                                    fontSize: 27,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                    color: Colors.white,
                                  ),
                                  children: [
                                    TextSpan(text: 'Lecture '),
                                    TextSpan(
                                      text: 'Sync',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFC9B6FF),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'synchronising',
                                style: TextStyle(
                                  fontFamily: Retro.pixel,
                                  fontSize: 12,
                                  letterSpacing: 2.4,
                                  color: Colors.white.withOpacity(0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Small twisting helix for loading states (model download, reading a PDF).
class SyncLoader extends StatefulWidget {
  const SyncLoader({super.key, this.height = 46, this.label});
  final double height;
  final String? label;

  @override
  State<SyncLoader> createState() => _SyncLoaderState();
}

class _SyncLoaderState extends State<SyncLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: widget.height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              painter: HelixPainter(
                phase: _c.value * 2 * math.pi,
                turns: 2.2,
                intensity: 0.5,
                thickness: 0.7,
                color: Retro.green,
                glowColor: Retro.green,
                samples: 170,
              ),
            ),
          ),
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 6),
          Text(widget.label!, style: Retro.small()),
        ],
      ],
    );
  }
}

/// Page transition with a soft lift, in keeping with the intro.
Route<T> syncRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.035), end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
  );
}
