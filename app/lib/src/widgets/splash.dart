import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Full-screen brand splash. Matches the HTML boot splash frame-for-frame, so the hand-over from
/// the browser to Flutter is invisible, then bursts out (logo zooms toward the viewer, shockwave
/// ring, fade) as soon as the app is ready. Reduced motion → a short plain fade.
class SplashGate extends StatefulWidget {
  const SplashGate({
    super.key,
    required this.ready,
    required this.reduceMotion,
    required this.subtitle,
    required this.child,
  });

  /// True once the first real screen (sign-in or dashboard) can be shown.
  final bool ready;
  final bool reduceMotion;
  final String subtitle;
  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with TickerProviderStateMixin {
  static const _minShow = Duration(
    milliseconds: 450,
  ); // the HTML splash already played the intro
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();
  final _shown = Stopwatch()..start();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _exit.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        _loop.stop();
        setState(() => _done = true);
      }
    });
    _maybeExit();
  }

  @override
  void didUpdateWidget(SplashGate old) {
    super.didUpdateWidget(old);
    _maybeExit();
  }

  void _maybeExit() {
    if (!widget.ready || _exit.isAnimating || _exit.isCompleted) return;
    final wait = _minShow - _shown.elapsed;
    Future.delayed(wait.isNegative ? Duration.zero : wait, () {
      if (!mounted || _exit.isAnimating || _exit.isCompleted) return;
      if (widget.reduceMotion || MediaQuery.disableAnimationsOf(context)) {
        _exit.duration = const Duration(milliseconds: 160);
      }
      _exit.forward();
    });
  }

  @override
  void dispose() {
    _exit.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final still =
        widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Keep the app out of the accessibility tree and unclickable until the splash has gone.
        ExcludeSemantics(
          excluding: !_done,
          child: IgnorePointer(child: widget.child),
        ),
        Semantics(
          liveRegion: true,
          label: 'Loading RDLG Apps',
          child: AnimatedBuilder(
            animation: Listenable.merge([_exit, _loop]),
            builder: (context, _) => _SplashFrame(
              exit: _exit.value,
              loop: _loop.value,
              still: still,
              subtitle: widget.subtitle,
            ),
          ),
        ),
      ],
    );
  }
}

class _SplashFrame extends StatelessWidget {
  const _SplashFrame({
    required this.exit,
    required this.loop,
    required this.still,
    required this.subtitle,
  });
  final double exit; // 0 → 1 during the exit
  final double loop; // 0 → 1 repeating (loading bar)
  final bool still;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final e = Curves.easeInCubic.transform(exit);
    final fade = still
        ? 1 - exit
        : 1 - Curves.easeIn.transform(((exit - .25) / .75).clamp(0, 1));
    final logoScale = still ? 1.0 : 1 + 2.2 * e;
    final textShift = still ? 0.0 : -40 * e;

    // The splash sits above the Navigator, so give it its own Material (text styles, no debug underline).
    return Material(
      type: MaterialType.transparency,
      child: Opacity(
        opacity: fade.clamp(0, 1),
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.16),
              radius: 1.15,
              colors: [Color(0xFF3B82F6), Color(0xFF1E40AF), Color(0xFF172554)],
              stops: [0, .55, 1],
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!still)
                // Exit shockwave from the logo.
                Transform.translate(
                  offset: const Offset(0, -46),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _ShockwavePainter(e),
                  ),
                ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: logoScale,
                    child: Container(
                      width: 180,
                      height: 112,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          colors: [Color(0x47FFFFFF), Color(0x00FFFFFF)],
                          stops: [0, .65],
                        ),
                      ),
                      child: const CustomPaint(
                        size: Size.square(112),
                        painter: _GlyphPainter(),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, textShift),
                    child: Opacity(
                      opacity: (1 - e * 1.6).clamp(0, 1),
                      child: Column(
                        children: [
                          const SizedBox(height: 22),
                          const Text(
                            'RDLG Apps',
                            style: TextStyle(
                              fontFamily: 'Atkinson',
                              fontWeight: FontWeight.w700,
                              fontSize: 38,
                              letterSpacing: -.6,
                              color: Colors.white,
                              height: 1.1,
                              shadows: [
                                Shadow(
                                  color: Color(0x59000000),
                                  blurRadius: 22,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle.toUpperCase(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Atkinson',
                              fontSize: 13,
                              letterSpacing: 2.3,
                              color: Color(0xFFBFDBFE),
                            ),
                          ),
                          const SizedBox(height: 22),
                          _LoadingBar(t: still ? .3 : loop),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingBar extends StatelessWidget {
  const _LoadingBar({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: Container(
      width: 150,
      height: 3,
      color: const Color(0x33FFFFFF),
      child: Align(
        alignment: Alignment(-2.6 + 5.2 * Curves.easeInOut.transform(t), 0),
        child: Container(width: 60, height: 3, color: Colors.white),
      ),
    ),
  );
}

/// The hub mark (same geometry as logo.svg), white on the brand gradient.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    final ring = Path()
      ..moveTo(32, 13.5)
      ..lineTo(48, 22.75)
      ..lineTo(48, 41.25)
      ..lineTo(32, 50.5)
      ..lineTo(16, 41.25)
      ..lineTo(16, 22.75)
      ..close();
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x59FFFFFF),
    );
    final spoke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    const c = Offset(32, 32);
    canvas
      ..drawLine(c, const Offset(32, 15.5), spoke)
      ..drawLine(c, const Offset(46.3, 40.25), spoke)
      ..drawLine(c, const Offset(17.7, 40.25), spoke)
      ..drawCircle(c, 6.5, Paint()..color = Colors.white);
    final outer = Paint()..color = const Color(0xFFBFDBFE);
    for (final o in const [
      Offset(32, 15.5),
      Offset(46.3, 40.25),
      Offset(17.7, 40.25),
    ]) {
      canvas.drawCircle(o, 4.5, outer);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => false;
}

class _ShockwavePainter extends CustomPainter {
  _ShockwavePainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final center = size.center(Offset.zero);
    final maxR =
        math.sqrt(size.width * size.width + size.height * size.height) / 2;
    for (final (delay, color) in const [
      (0.0, Color(0xFFFFFFFF)),
      (0.12, Color(0xFFBFDBFE)),
    ]) {
      final p = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      canvas.drawCircle(
        center,
        40 + maxR * p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 + 10 * (1 - p)
          ..color = color.withValues(alpha: .75 * (1 - p)),
      );
    }
  }

  @override
  bool shouldRepaint(_ShockwavePainter old) => old.t != t;
}
