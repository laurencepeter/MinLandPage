import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../controller.dart';
import '../prefs.dart';
import '../theme.dart';
import 'net_image.dart';

const double kWide = 720;

void showToast(BuildContext context, String message, {bool error = false}) {
  final c = context.hub;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Semantics(liveRegion: true, child: Text(message)),
      backgroundColor: error ? c.danger : null,
      duration: Duration(seconds: error ? 5 : 3),
    ));
}

Future<bool> confirm(BuildContext context, String title, {String? body, String action = 'Delete'}) async {
  final c = context.hub;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class HubLogo extends StatelessWidget {
  const HubLogo({super.key, this.size = 30});
  final double size;
  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: SvgPicture.asset('assets/images/logo.svg', width: size, height: size));
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border, width: c.borderWidth),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: child,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: context.hub.muted),
        ),
      );
}

// ---------------- Theme + accessibility controls ----------------

IconData themeIcon(ThemeMode m) => switch (m) {
      ThemeMode.system => Icons.brightness_auto_outlined,
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
    };

class ThemeToggle extends StatelessWidget {
  const ThemeToggle({super.key});
  @override
  Widget build(BuildContext context) {
    final prefs = AppScope.of(context).prefs;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => IconButton(
        tooltip: 'Theme: ${prefs.themeMode.name} (tap to change)',
        icon: Icon(themeIcon(prefs.themeMode)),
        onPressed: () => prefs.setThemeMode(prefs.nextThemeMode),
      ),
    );
  }
}

class A11yButton extends StatelessWidget {
  const A11yButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Display & accessibility',
        icon: const Icon(Icons.accessibility_new),
        onPressed: () => showA11ySheet(context),
      );
}

Future<void> showA11ySheet(BuildContext context) {
  final prefs = AppScope.of(context).prefs;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: prefs,
      builder: (ctx, _) => _A11ySheet(prefs: prefs),
    ),
  );
}

class _A11ySheet extends StatelessWidget {
  const _A11ySheet({required this.prefs});
  final Prefs prefs;

  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    Widget toggle(String title, String hint, bool value, Future<void> Function(bool) set) => SwitchListTile(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(hint, style: TextStyle(color: c.muted)),
          value: value,
          onChanged: set,
          contentPadding: EdgeInsets.zero,
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Semantics(header: true, child: Text('Display & accessibility', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
          const SizedBox(height: 16),
          const Text('Theme', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
              ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
            ],
            selected: {prefs.themeMode},
            onSelectionChanged: (s) => prefs.setThemeMode(s.first),
          ),
          const SizedBox(height: 20),
          const Text('Text size', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in Prefs.textScales.entries)
                ChoiceChip(label: Text(e.value), selected: prefs.textScale == e.key, onSelected: (_) => prefs.setTextScale(e.key)),
            ],
          ),
          const SizedBox(height: 12),
          toggle('High contrast', 'Stronger text and border contrast', prefs.highContrast, prefs.setHighContrast),
          toggle('Extra text spacing', 'Wider letter, word and line spacing', prefs.extraSpacing, prefs.setExtraSpacing),
          toggle('Underline links', 'Underline every service name', prefs.underlineLinks, prefs.setUnderlineLinks),
          toggle('Large focus outline', 'Thicker outline on the focused item', prefs.largeFocus, prefs.setLargeFocus),
          toggle('Reduce motion', 'Turn off animations and transitions', prefs.reduceMotion, prefs.setReduceMotion),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(onPressed: prefs.reset, child: const Text('Reset to defaults')),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------- Top bar ----------------

class TopBar extends StatelessWidget {
  const TopBar({super.key, this.tab, this.onTab});

  /// 0 = dashboard, 1 = admin (wide layouts show these as tabs).
  final int? tab;
  final ValueChanged<int>? onTab;

  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final me = hc.me;
    final b = hc.branding;
    final c = context.hub;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= kWide;

    Widget navTab(String label, int i) {
      final selected = tab == i;
      return Semantics(
        selected: selected,
        button: true,
        child: TextButton(
          onPressed: () => onTab?.call(i),
          style: TextButton.styleFrom(
            foregroundColor: selected ? c.text : c.muted,
            backgroundColor: selected ? c.surface2 : null,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          Semantics(
            label: 'Systems Hub',
            header: true,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const HubLogo(),
              const SizedBox(width: 10),
              ExcludeSemantics(child: Text('Systems Hub', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: c.text))),
            ]),
          ),
          if ((b.logo || b.ministryName.isNotEmpty) && width >= 480) ...[
            Container(width: 1, height: 28, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 12)),
            if (b.logo) NetImage(b.logoPath, size: 30, auth: false, label: b.ministryName.isEmpty ? 'Ministry logo' : '${b.ministryName} logo'),
            if (b.ministryName.isNotEmpty && width >= 900) ...[
              const SizedBox(width: 8),
              Flexible(child: Text(b.ministryName, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 13, fontWeight: FontWeight.w500))),
            ],
          ],
          if (wide && me?.isAdmin == true) ...[
            const SizedBox(width: 12),
            navTab('Dashboard', 0),
            const SizedBox(width: 4),
            navTab('Admin', 1),
          ],
          const Spacer(),
          const A11yButton(),
          const SizedBox(width: 6),
          const ThemeToggle(),
          const SizedBox(width: 6),
          if (me != null) _AccountMenu(),
        ],
      ),
    );
  }
}

class _AccountMenu extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final me = hc.me!;
    final c = context.hub;
    return PopupMenuButton<String>(
      tooltip: 'Account: ${me.name}',
      position: PopupMenuPosition.under,
      onSelected: (v) {
        if (v == 'signout') hc.signOut();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(me.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
            if (me.email.isNotEmpty) Text(me.email, style: TextStyle(color: c.muted, fontSize: 13)),
          ]),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'signout', child: ListTile(leading: Icon(Icons.logout), title: Text('Sign out'), contentPadding: EdgeInsets.zero)),
      ],
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface2, border: Border.all(color: c.border, width: c.borderWidth)),
        child: Text(me.initials, style: TextStyle(fontWeight: FontWeight.w700, color: c.text, fontSize: 14)),
      ),
    );
  }
}
