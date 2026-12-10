import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/link.dart';
import 'package:url_launcher/url_launcher.dart';

import '../controller.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/net_image.dart';
import '../widgets/status.dart';
import 'admin.dart';

/// Signed-in shell: top bar + dashboard, with Admin for admins
/// (bottom navigation on phones, tabs in the top bar on wide screens).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final isAdmin = hc.me?.isAdmin == true;
    final wide = MediaQuery.sizeOf(context).width >= kWide;
    final tab = isAdmin ? _tab : 0;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: TopBar(tab: tab, onTab: (i) => setState(() => _tab = i)),
                ),
              ),
            ),
            Expanded(child: tab == 0 ? const DashboardView() : const AdminView()),
          ],
        ),
      ),
      bottomNavigationBar: isAdmin && !wide
          ? NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.apps_outlined), selectedIcon: Icon(Icons.apps), label: 'Dashboard'),
                NavigationDestination(icon: Icon(Icons.admin_panel_settings_outlined), selectedIcon: Icon(Icons.admin_panel_settings), label: 'Admin'),
              ],
            )
          : null,
    );
  }
}

class DashboardView extends StatefulWidget {
  const DashboardView({super.key});
  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _q = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Keep service status fresh while the dashboard is open.
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) AppScope.of(context).refreshLinks().catchError((_) {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _open(HubLink l) async {
    final uri = Uri.tryParse(l.url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    if (!ok && mounted) showToast(context, 'Couldn\'t open ${l.name}', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final me = hc.me!;
    final data = hc.links;
    final c = context.hub;
    final q = _q.trim().toLowerCase();

    final sections = <Widget>[];
    var shown = 0;
    if (data != null) {
      for (final cat in data.categories) {
        final links = data.links
            .where((l) => l.categoryId == cat.id)
            .where((l) => q.isEmpty || '${l.name} ${l.description} ${cat.name}'.toLowerCase().contains(q))
            .toList();
        if (links.isEmpty) continue;
        shown += links.length;
        sections.add(Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 12),
          child: SectionLabel(cat.name),
        ));
        sections.add(_CardGrid(children: [for (final l in links) LinkCard(link: l)]));
      }
    }

    final emptyText = data == null
        ? null
        : data.links.isEmpty
            ? (me.isAdmin ? 'No links yet — add some in Admin.' : 'No services have been shared with you yet.')
            : (shown == 0 ? 'No services match.' : null);

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.slash): () => _searchFocus.requestFocus()},
      child: RefreshIndicator(
        onRefresh: () async {
          try {
            await hc.refreshLinks();
          } catch (e) {
            if (context.mounted) showToast(context, '$e', error: true);
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 48),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 12,
                      spacing: 16,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Hi, ${me.firstName}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: c.text)),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: TextField(
                            controller: _search,
                            focusNode: _searchFocus,
                            onChanged: (v) => setState(() => _q = v),
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) {
                              final first = data?.links.where((l) => !l.locked && '${l.name} ${l.description}'.toLowerCase().contains(q)).firstOrNull;
                              if (first != null) _open(first);
                            },
                            decoration: InputDecoration(
                              hintText: 'Search services…',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _q.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      style: IconButton.styleFrom(side: BorderSide.none),
                                      icon: const Icon(Icons.close),
                                      onPressed: () => setState(() {
                                        _search.clear();
                                        _q = '';
                                      }),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (data == null)
                      const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
                    ...sections,
                    if (emptyText != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Semantics(liveRegion: true, child: Text(emptyText, textAlign: TextAlign.center, style: TextStyle(color: c.muted))),
                      ),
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

/// Responsive grid: 1 column on phones, more as width allows (min ~280px per card).
class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(builder: (context, box) {
      const gap = 12.0;
      final minW = 280 * scale.clamp(1.0, 1.4);
      final cols = (box.maxWidth / minW).floor().clamp(1, 4);
      final w = (box.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

class LinkCard extends StatefulWidget {
  const LinkCard({super.key, required this.link});
  final HubLink link;
  @override
  State<LinkCard> createState() => _LinkCardState();
}

class _LinkCardState extends State<LinkCard> {
  bool _focused = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final l = widget.link;
    final c = context.hub;
    final prefs = AppScope.of(context).prefs;
    final locked = l.locked;
    final motion = !prefs.reduceMotion;

    final borderColor = _focused ? c.accent : (_hover && !locked ? Color.lerp(c.border, c.accent, .5)! : c.border);
    final borderWidth = _focused ? (prefs.largeFocus ? 4.0 : 2.0) : c.borderWidth;

    final content = Row(
      children: [
        IconTile(path: iconPath(l.icon), name: l.name, greyscale: locked),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.name,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: c.text,
                  decoration: prefs.underlineLinks && !locked ? TextDecoration.underline : null,
                ),
              ),
              if (locked)
                Row(children: [
                  Icon(Icons.lock_outline, size: 14, color: c.muted),
                  const SizedBox(width: 4),
                  Text('No access', style: TextStyle(color: c.muted, fontSize: 13)),
                ])
              else ...[
                if (l.description.isNotEmpty) Text(l.description, style: TextStyle(color: c.muted, fontSize: 14)),
                Text(l.host, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12, fontFamily: 'monospace')),
                const SizedBox(height: 6),
                StatusRow(status: l.status),
              ],
            ],
          ),
        ),
        if (!locked) ExcludeSemantics(child: Icon(Icons.open_in_new, size: 18, color: c.muted)),
      ],
    );

    final card = AnimatedContainer(
      duration: motion ? const Duration(milliseconds: 150) : Duration.zero,
      transform: Matrix4.translationValues(0, _hover && motion && !locked ? -2 : 0, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: locked ? null : [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: content,
    );

    if (locked) {
      return Semantics(
        label: '${l.name}, no access',
        enabled: false,
        excludeSemantics: true,
        child: Tooltip(message: 'You don\'t have access to this service', child: Opacity(opacity: .6, child: card)),
      );
    }

    // One real link that opens the service in a new tab (web) or the browser (Android). Using Link
    // (not an <a href> plus a tap handler) avoids opening the service twice, and gives
    // right-click / middle-click "open in new tab" for free.
    return Link(
      uri: Uri.tryParse(l.url),
      target: LinkTarget.blank,
      builder: (context, followLink) => Semantics(
        // Link adds the link role and URL; this supplies the spoken label.
        label: 'Open ${l.name}${l.description.isEmpty ? '' : ', ${l.description}'}. ${statusText(l.status)}',
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: followLink,
            onFocusChange: (f) => setState(() => _focused = f),
            onHover: kIsWeb || defaultTargetPlatform == TargetPlatform.windows ? (h) => setState(() => _hover = h) : null,
            child: card,
          ),
        ),
      ),
    );
  }
}
