import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// Glowing status dot. Pulses while online unless the user asked for reduced motion.
class StatusDot extends StatefulWidget {
  const StatusDot({super.key, required this.color, this.pulse = false, this.size = 10});
  final Color color;
  final bool pulse;
  final double size;
  @override
  State<StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<StatusDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  void _sync(bool animate) {
    if (animate && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!animate && _c.isAnimating) {
      _c.stop();
      _c.value = .6;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(widget.pulse && !MediaQuery.disableAnimationsOf(context));
  }

  @override
  void didUpdateWidget(StatusDot old) {
    super.didUpdateWidget(old);
    _sync(widget.pulse && !MediaQuery.disableAnimationsOf(context));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = widget.pulse ? (_c.isAnimating ? _c.value : .6) : 0.0;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: widget.pulse
                ? [BoxShadow(color: widget.color.withValues(alpha: .25 + .35 * t), blurRadius: 4 + 8 * t, spreadRadius: 1 + 3 * t)]
                : null,
          ),
        );
      },
    );
  }
}

/// Text describing a status, for screen readers and tooltips.
String statusText(LinkStatus? s, {bool admin = false}) {
  if (s == null) return 'status not checked yet';
  final parts = <String>[s.online ? 'online' : 'offline'];
  if (s.isProtected) parts.add('protected by Authentik');
  if (admin && s.isUnprotected) parts.add('not protected by Authentik');
  return parts.join(', ');
}

/// "● Online  🛡 Authentik" row. Colour is never the only signal: each state has a text label.
class StatusRow extends StatelessWidget {
  const StatusRow({super.key, required this.status, this.admin = false});
  final LinkStatus? status;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    final s = status;
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.muted);

    Widget badge(IconData icon, String label, Color color, {String? tooltip}) => Tooltip(
          message: tooltip ?? label,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: color.withValues(alpha: .45)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
        );

    final children = <Widget>[];
    if (s == null) {
      children.add(Row(mainAxisSize: MainAxisSize.min, children: [
        StatusDot(color: c.muted),
        const SizedBox(width: 6),
        Text('Checking…', style: small),
      ]));
    } else {
      final color = s.online ? c.ok : c.danger;
      var label = s.online ? 'Online' : 'Offline';
      if (admin && !s.online && s.error != null) label = 'Offline · ${s.error}';
      if (admin && s.httpStatus != null && !s.online) label = 'Offline · HTTP ${s.httpStatus}';
      children.add(Row(mainAxisSize: MainAxisSize.min, children: [
        StatusDot(color: color, pulse: s.online),
        const SizedBox(width: 6),
        Text(label, style: small.copyWith(color: color)),
      ]));
      if (s.isProtected) {
        children.add(badge(Icons.verified_user, 'Authentik', c.accent,
            tooltip: s.protection == 'in-app' ? 'Signs in with Authentik inside the app' : 'Protected by Authentik'));
      } else if (admin && s.isUnprotected) {
        children.add(badge(Icons.warning_amber_rounded, 'Not protected', c.danger, tooltip: 'Opens without signing in to Authentik'));
      }
    }
    return ExcludeSemantics(child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: children));
  }
}
