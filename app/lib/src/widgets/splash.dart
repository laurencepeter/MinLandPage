import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Brand palette for the splash. Always dark: it's a short brand moment, and it
/// matches the HTML splash in web/index.html so the web hand-off is seamless.
abstract final class _K {
  static const bgTop = Color(0xFF0B1430);
  static const bg = Color(0xFF05070D);
  static const blue = Color(0xFF2563EB);
  static const violet = Color(0xFF7C3AED);
  static const cyan = Color(0xFF22D3EE);
  static const indigo = Color(0xFF818CF8);
  static const lilac = Color(0xFFA78BFA);
  static const text = Color(0xFFE0ECFF);
  static const muted = Color(0xFF8EA3C7);
}

/// Shows [SplashScreen] until [ready], then cross-fades to [child].
///
/// On native the intro is held for at least [minDuration] so it isn't a flash;
/// on web the HTML splash already played it, so there's no hold. Reduce-motion skips the hold.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.ready, required this.child, this.minDuration = const Duration(milliseconds: 1300)});
  final bool ready;
  final Widget child;
  final Duration minDuration;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _held = !kIsWeb;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_held) _timer = Timer(widget.minDuration, () => mounted ? setState(() => _held = false) : null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final show = widget.ready && (!_held || still);
    return AnimatedSwitcher(
      duration: still ? Duration.zero : const Duration(milliseconds: 600),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(a), child: child),
      ),
      child: show
          ? KeyedSubtree(key: ValueKey(widget.child.runtimeType), child: widget.child)
          : const SplashScreen(key: ValueKey(SplashScreen)),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // Web starts fully drawn: the HTML splash already played the intro underneath.
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400), value: kIsWeb ? 1 : 0);
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    if (still) {
      _intro.value = 1;
      _loop.stop();
    } else {
      _intro.forward();
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  Animation<double> _seg(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(a, b, curve: c));

  @override
  Widget build(BuildContext context) {
    final rise1 = _seg(.35, .8), rise2 = _seg(.5, .95), rise3 = _seg(.65, 1);
    Widget rise(Animation<double> a, Widget child) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(a), child: child),
        );

    return Scaffold(
      backgroundColor: _K.bg,
      body: Semantics(
        label: 'Loading RDLG Apps',
        liveRegion: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: _BackdropPainter(_loop))),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 132px layout box (same as the HTML splash); the orbit ring overflows it.
                      SizedBox.square(
                        dimension: 132,
                        child: OverflowBox(
                          maxWidth: 160,
                          maxHeight: 160,
                          child: RepaintBoundary(
                            child: SizedBox.square(dimension: 160, child: CustomPaint(painter: _MarkPainter(_intro, _loop))),
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      rise(rise1, _Shimmer(loop: _loop, child: const Text('RDLG Apps', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: 1.6, height: 1.2, color: Colors.white)))),
                      const SizedBox(height: 10),
                      rise(rise2, const Text('ONE SIGN-IN · EVERY SERVICE', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, letterSpacing: 2.2, color: _K.muted))),
                      const SizedBox(height: 30),
                      rise(rise3, RepaintBoundary(child: SizedBox(width: 180, height: 3, child: CustomPaint(painter: _StreakPainter(_loop, moving: !(_still ?? false)))))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Light sweep across the wordmark.
class _Shimmer extends AnimatedWidget {
  const _Shimmer({required Animation<double> loop, required this.child}) : super(listenable: loop);
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = ((listenable as Animation<double>).value * 4.6) % 1; // ~2.6s per sweep
    final x = -1.5 + 3 * t;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment(x - 1, -.3),
        end: Alignment(x + 1, .3),
        colors: const [_K.text, _K.text, _K.cyan, _K.text, _K.text],
        stops: const [0, .4, .5, .6, 1],
      ).createShader(r),
      child: child,
    );
  }
}

/// Aurora blobs, perspective grid floor and flowing light ribbons.
class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final m = math.max(s.width, s.height);
    final p = t.value * 2 * math.pi;

    canvas.drawRect(
      rect,
      Paint()..shader = RadialGradient(center: const Alignment(0, -.2), radius: 1.2, colors: const [_K.bgTop, _K.bg], stops: const [0, .6]).createShader(rect),
    );

    void blob(Offset c, double r, Color col, double a) => canvas.drawCircle(
          c,
          r,
          Paint()..shader = RadialGradient(colors: [col.withValues(alpha: a), col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
        );
    blob(Offset(s.width * (.1 + .12 * math.sin(p)), s.height * (.05 + .1 * math.cos(p * 2))), m * .55, _K.blue, .5);
    blob(Offset(s.width * (.95 - .12 * math.cos(p)), s.height * (.95 - .1 * math.sin(p * 2))), m * .6, _K.violet, .45);
    blob(Offset(s.width * (.5 + .2 * math.sin(p + 1)), s.height * 1.1), m * .5, _K.cyan, .22);

    _grid(canvas, s, t.value);

    final band = s.height * .75;
    _wave(canvas, s, y: band, amp: s.height * .1, phase: p * 3, width: 2, colors: const [_K.cyan, _K.indigo, _K.cyan], alpha: .8);
    _wave(canvas, s, y: band + s.height * .03, amp: s.height * .08, phase: p * 3 + .8, width: 1, colors: const [_K.cyan, _K.indigo, _K.cyan], alpha: .45);
    _wave(canvas, s, y: band - s.height * .02, amp: s.height * .09, phase: -p * 2 + 2, width: 1.5, colors: const [_K.lilac, _K.lilac, _K.lilac], alpha: .45);
  }

  void _grid(Canvas canvas, Size s, double v) {
    final top = s.height * .66, h = s.height - top;
    final paint = Paint()..strokeWidth = 1;
    final cx = s.width / 2;
    // Horizontal lines rushing toward the viewer (perspective spacing), fading at the horizon.
    final scroll = (v * 7.5) % 1;
    for (var i = 0; i < 14; i++) {
      final d = (i + scroll) / 14; // 0 at horizon → 1 at bottom
      final y = top + h * d * d;
      paint.color = const Color(0xFF60A5FA).withValues(alpha: .2 * d);
      canvas.drawLine(Offset(0, y), Offset(s.width, y), paint);
    }
    // Lines converging to a vanishing point.
    for (var i = -10; i <= 10; i++) {
      final x = cx + i * s.width * .12;
      paint.shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
        const Color(0xFF60A5FA).withValues(alpha: 0),
        const Color(0xFF60A5FA).withValues(alpha: .3),
      ]).createShader(Rect.fromLTWH(0, top, s.width, h));
      canvas.drawLine(Offset(cx + i * s.width * .015, top), Offset(x, s.height), paint);
    }
    paint.shader = null;
  }

  void _wave(Canvas canvas, Size s, {required double y, required double amp, required double phase, required double width, required List<Color> colors, required double alpha}) {
    final path = Path()..moveTo(0, y);
    const steps = 140;
    for (var i = 1; i <= steps; i++) {
      final x = s.width * i / steps;
      final k = x / s.width * 2 * math.pi * 2;
      path.lineTo(x, y + amp * math.sin(k + phase) + amp * .12 * math.sin(k * 2.3 - phase * .7));
    }
    final r = Rect.fromLTWH(0, y - amp * 2, s.width, amp * 4);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(colors: [
          colors[0].withValues(alpha: 0),
          for (final c in colors) c.withValues(alpha: alpha),
          colors.last.withValues(alpha: 0),
        ]).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.t != t;
}

/// The hub logo drawing itself: hex traces, spokes shoot out, nodes pop; orbit ring + glow loop.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.intro, this.loop) : super(repaint: Listenable.merge([intro, loop]));
  final Animation<double> intro, loop;

  static double _iv(double v, double a, double b, [Curve c = Curves.easeInOutCubic]) => c.transform(((v - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final v = intro.value;
    final c = size.center(Offset.zero);
    final mark = size.width * .825; // 132 of 160, same as the HTML splash
    final u = mark / 64; // logo viewBox units
    Offset pt(double x, double y) => c + Offset((x - 32) * u, (y - 32) * u);

    // Breathing glow.
    final breathe = .5 + .5 * math.sin(loop.value * 2 * math.pi * 5);
    final gr = mark * (.42 + .08 * breathe) * _iv(v, 0, .5);
    if (gr > 0) {
      canvas.drawCircle(c, gr * 1.4, Paint()..shader = RadialGradient(colors: [_K.blue.withValues(alpha: .55 - .15 * breathe), _K.blue.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: gr * 1.4)));
    }

    // Orbit ring (comet sweep).
    final ringA = _iv(v, .1, .5);
    if (ringA > 0) {
      final rr = Rect.fromCircle(center: c, radius: size.width / 2 - 2);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(loop.value * 2 * math.pi * 6.6); // ~1.8s per turn
      canvas.translate(-c.dx, -c.dy);
      canvas.drawArc(
        rr,
        0,
        2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(colors: [
            _K.cyan.withValues(alpha: 0),
            _K.cyan.withValues(alpha: 0),
            _K.cyan.withValues(alpha: ringA),
            const Color(0xFF60A5FA).withValues(alpha: ringA),
            _K.lilac.withValues(alpha: ringA),
          ], stops: const [0, .55, .75, .9, 1]).createShader(rr),
      );
      canvas.restore();
    }

    // Tile.
    final tileT = _iv(v, 0, .3, Curves.easeOutBack);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(.6 + .4 * tileT);
    canvas.translate(-c.dx, -c.dy);
    final tile = Rect.fromCenter(center: c, width: mark, height: mark);
    canvas.drawRRect(
      RRect.fromRectAndRadius(tile, Radius.circular(16 * u)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF3B82F6).withValues(alpha: tileT), const Color(0xFF1E3A8A).withValues(alpha: tileT)],
        ).createShader(tile),
    );
    canvas.restore();
    if (tileT <= 0) return;

    // Hex traces itself.
    final hex = Path()
      ..moveTo(pt(32, 13.5).dx, pt(32, 13.5).dy)
      ..lineTo(pt(48, 22.75).dx, pt(48, 22.75).dy)
      ..lineTo(pt(48, 41.25).dx, pt(48, 41.25).dy)
      ..lineTo(pt(32, 50.5).dx, pt(32, 50.5).dy)
      ..lineTo(pt(16, 41.25).dx, pt(16, 41.25).dy)
      ..lineTo(pt(16, 22.75).dx, pt(16, 22.75).dy)
      ..close();
    _trace(canvas, hex, _iv(v, .07, .7), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * u
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: .45));

    // Spokes shoot out.
    final spoke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * u
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    final ends = [pt(32, 15.5), pt(46.3, 40.25), pt(17.7, 40.25)];
    for (var i = 0; i < 3; i++) {
      final k = _iv(v, .4 + i * .07, .72 + i * .07, Curves.easeOutCubic);
      if (k > 0) canvas.drawLine(c, Offset.lerp(c, ends[i], k)!, spoke);
    }

    // Nodes pop with overshoot.
    void node(Offset o, double r, Color col, double a) {
      final k = Curves.elasticOut.transform(_iv(v, a, (a + .4).clamp(0, 1), Curves.linear));
      if (k > 0) canvas.drawCircle(o, r * u * k, Paint()..color = col);
    }

    node(c, 6.5, Colors.white, .28);
    for (var i = 0; i < 3; i++) {
      node(ends[i], 4.5, const Color(0xFFBFDBFE), .62 + i * .07);
    }
  }

  void _trace(Canvas canvas, Path path, double t, Paint paint) {
    if (t <= 0) return;
    if (t >= 1) return canvas.drawPath(path, paint);
    for (final ui.PathMetric m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.intro != intro || old.loop != loop;
}

/// Indeterminate progress: a gradient streak sliding through a faint track.
class _StreakPainter extends CustomPainter {
  _StreakPainter(this.t, {required this.moving}) : super(repaint: t);
  final Animation<double> t;
  final bool moving;

  @override
  void paint(Canvas canvas, Size s) {
    final track = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height));
    canvas.drawRRect(track, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: .15));
    canvas.save();
    canvas.clipRRect(track);
    final w = s.width * .4;
    final k = moving ? Curves.easeInOutCubic.transform((t.value * 11) % 1) : .5; // ~1.1s per pass
    final x = -w + (s.width + w) * k;
    final r = Rect.fromLTWH(x, 0, w, s.height);
    canvas.drawRect(
      r,
      Paint()..shader = LinearGradient(colors: [_K.cyan.withValues(alpha: 0), _K.cyan, _K.lilac, _K.lilac.withValues(alpha: 0)]).createShader(r),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StreakPainter old) => old.t != t || old.moving != moving;
}
