import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../controller.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/net_image.dart';
import '../widgets/status.dart';

const _maxUpload = 1024 * 1024;

/// Picks an image and uploads it to the hub. Returns the stored image, or null.
Future<UploadedImage?> pickAndUpload(BuildContext context) async {
  final api = AppScope.of(context).api;
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp', 'svg', 'ico']);
  if (file == null) return null;
  final Uint8List bytes = await file.readAsBytes();
  if (!context.mounted) return null;
  if (bytes.length > _maxUpload) {
    showToast(context, 'Image too large (max 1 MB)', error: true);
    return null;
  }
  try {
    final res = await api.upload(file.name, bytes);
    return UploadedImage.fromJson(res);
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
    return null;
  }
}

class AdminView extends StatefulWidget {
  const AdminView({super.key});
  @override
  State<AdminView> createState() => _AdminViewState();
}

class _AdminViewState extends State<AdminView> {
  AdminData? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final hc = AppScope.of(context);
    try {
      final d = AdminData.fromJson((await hc.api.get('/api/admin/data')) as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
      hc.refreshLinks().catchError((_) {});
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Runs an admin action with error toast + reload.
  Future<bool> _run(Future<void> Function() action, String success) async {
    try {
      await action();
      if (mounted) showToast(context, success);
      await _reload();
      return true;
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (_error != null) return Center(child: Text(_error!, style: TextStyle(color: context.hub.danger)));
    if (d == null) return const Center(child: CircularProgressIndicator());
    final narrow = MediaQuery.sizeOf(context).width < 600;

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: TabBar(
                isScrollable: narrow,
                tabAlignment: narrow ? TabAlignment.start : null,
                tabs: const [
                  Tab(icon: Icon(Icons.link), text: 'Links'),
                  Tab(icon: Icon(Icons.folder_outlined), text: 'Categories'),
                  Tab(icon: Icon(Icons.account_balance_outlined), text: 'Branding'),
                  Tab(icon: Icon(Icons.tune), text: 'Settings'),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _LinksTab(data: d, run: _run),
                _CategoriesTab(data: d, run: _run),
                _BrandingTab(data: d, run: _run, onUploaded: _reload),
                _SettingsTab(data: d, run: _run),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Run = Future<bool> Function(Future<void> Function() action, String success);

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 48),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ],
      );
}

// ---------------- Links ----------------

class _LinksTab extends StatelessWidget {
  const _LinksTab({required this.data, required this.run});
  final AdminData data;
  final _Run run;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    final c = context.hub;
    final children = <Widget>[
      Row(children: [
        Expanded(child: Text('${data.links.length} links', style: TextStyle(color: c.muted))),
        OutlinedButton.icon(
          onPressed: () => run(() => api.post('/api/admin/status/check'), 'Status updated'),
          icon: const Icon(Icons.refresh),
          label: const Text('Check now'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: () async {
            if (await openLinkForm(context, data) == true) await run(() async {}, 'Link added');
          },
          icon: const Icon(Icons.add),
          label: const Text('Add link'),
        ),
      ]),
    ];

    for (final cat in data.categories) {
      final links = data.links.where((l) => l.categoryId == cat.id).toList();
      if (links.isEmpty) continue;
      children
        ..add(Padding(padding: const EdgeInsets.only(top: 24, bottom: 10), child: SectionLabel(cat.name)))
        ..add(Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final l in links)
              ListTile(
                leading: IconTile(path: iconPath(l.icon), name: l.name, size: 40),
                title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12, fontFamily: 'monospace')),
                    const SizedBox(height: 4),
                    Semantics(label: statusText(l.status, admin: true), child: StatusRow(status: l.status, admin: true)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 4, runSpacing: 4, children: [
                      if (l.groups.isEmpty) _Chip('Everyone', color: c.ok) else for (final g in l.groups) _Chip(g),
                    ]),
                  ],
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Edit ${l.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () async {
                      if (await openLinkForm(context, data, link: l) == true) await run(() async {}, 'Link updated');
                    },
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Delete ${l.name}',
                    color: c.danger,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context, 'Delete “${l.name}”?')) {
                        await run(() => api.delete('/api/admin/links/${l.id}'), 'Link deleted');
                      }
                    },
                  ),
                ]),
              ),
          ]),
        ));
    }
    return _Page(children: children);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {this.color});
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.border)),
      child: Text(label, style: TextStyle(fontSize: 12, color: color ?? c.muted)),
    );
  }
}

/// Add/edit form. Phones: full-screen page. Wide screens: dialog.
Future<bool?> openLinkForm(BuildContext context, AdminData data, {HubLink? link}) {
  final form = LinkForm(data: data, link: link);
  if (MediaQuery.sizeOf(context).width < 700) {
    return Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => form));
  }
  return showDialog<bool>(
    context: context,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 820), child: form),
    ),
  );
}

class LinkForm extends StatefulWidget {
  const LinkForm({super.key, required this.data, this.link});
  final AdminData data;
  final HubLink? link;
  @override
  State<LinkForm> createState() => _LinkFormState();
}

class _LinkFormState extends State<LinkForm> {
  static const _newCat = -1;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.link?.name);
  late final _url = TextEditingController(text: widget.link?.url);
  late final _desc = TextEditingController(text: widget.link?.description);
  late final _groups = TextEditingController(text: widget.link?.groups.join(', '));
  late final _sort = TextEditingController(text: '${widget.link?.sort ?? 0}');
  final _newCategory = TextEditingController();
  late int? _category = widget.link?.categoryId;
  late String _icon = widget.link?.icon ?? '';
  late bool _ssoInApp = widget.link?.ssoInApp ?? false;
  late final List<UploadedImage> _images = [...widget.data.images];
  bool _saving = false;

  @override
  void dispose() {
    for (final t in [_name, _url, _desc, _groups, _sort, _newCategory]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final api = AppScope.of(context).api;
    final body = <String, dynamic>{
      'name': _name.text,
      'url': _url.text.trim(),
      'description': _desc.text,
      'icon': _icon,
      'groups': _groups.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
      'sort': _sort.text.trim(),
      'ssoInApp': _ssoInApp,
      if (_category == _newCat) 'newCategory': _newCategory.text else 'categoryId': _category,
    };
    setState(() => _saving = true);
    try {
      if (widget.link == null) {
        await api.post('/api/admin/links', body);
      } else {
        await api.put('/api/admin/links/${widget.link!.id}', body);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    final editing = widget.link != null;

    Widget label(String t) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)));
    String? required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

    Widget iconOption(String value, String tooltip, Widget child) {
      final selected = _icon == value;
      return Semantics(
        selected: selected,
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _icon = value),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.tile,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? c.accent : Colors.transparent, width: 2.5),
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit “${widget.link!.name}”' : 'Add link'),
        leading: IconButton(tooltip: 'Cancel', style: IconButton.styleFrom(side: BorderSide.none), icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _saving ? null : _save, child: Text(editing ? 'Save' : 'Add')),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            label('Name'),
            TextFormField(controller: _name, maxLength: 80, validator: required, textInputAction: TextInputAction.next),
            label('URL'),
            TextFormField(
              controller: _url,
              maxLength: 2048,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'https://service.example.gov', counterText: ''),
              validator: (v) {
                final u = Uri.tryParse(v?.trim() ?? '');
                if (u == null || !(u.isScheme('https') || u.isScheme('http')) || u.host.isEmpty) return 'Enter a full https:// address';
                return null;
              },
            ),
            const SizedBox(height: 16),
            label('Description'),
            TextFormField(controller: _desc, maxLength: 160, decoration: const InputDecoration(hintText: 'Optional')),
            label('Category'),
            DropdownButtonFormField<int>(
              initialValue: _category,
              hint: const Text('Choose a category…'),
              items: [
                for (final cat in widget.data.categories) DropdownMenuItem(value: cat.id, child: Text(cat.name)),
                const DropdownMenuItem(value: _newCat, child: Text('+ New category…')),
              ],
              onChanged: (v) => setState(() => _category = v),
              validator: (v) => v == null ? 'Choose a category' : null,
            ),
            if (_category == _newCat) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _newCategory,
                autofocus: true,
                maxLength: 60,
                decoration: const InputDecoration(hintText: 'New category name'),
                validator: required,
              ),
            ],
            const SizedBox(height: 16),
            label('Icon'),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  iconOption('', 'No icon (shows first letter)', const Text('Aa', style: TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.w700))),
                  for (final img in _images) iconOption(img.ref, 'Uploaded: ${img.name}', NetImage('/icons/${img.id}', size: 26)),
                  for (final f in widget.data.builtinIcons) iconOption(f, f.replaceAll('.svg', ''), NetImage('/hub-static/icons/$f', size: 26)),
                  Tooltip(
                    message: 'Upload icon',
                    child: Semantics(
                      button: true,
                      label: 'Upload icon',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () async {
                          final img = await pickAndUpload(context);
                          if (img != null) {
                            setState(() {
                              _images.insert(0, img);
                              _icon = img.ref;
                            });
                            if (context.mounted) showToast(context, 'Icon uploaded');
                          }
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: c.muted, width: 1.5)),
                          child: Icon(Icons.upload, color: c.muted),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Pick one, or upload your own (PNG, JPEG, WebP, ICO or SVG · max 1 MB).', style: TextStyle(color: c.muted, fontSize: 13)),
            ),
            const SizedBox(height: 16),
            label('Visible to groups'),
            TextFormField(controller: _groups, decoration: const InputDecoration(hintText: 'Everyone signed in')),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Comma-separated Authentik group names. Empty = everyone.', style: TextStyle(color: c.muted, fontSize: 13)),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _ssoInApp,
              onChanged: (v) => setState(() => _ssoInApp = v),
              title: const Text('Signs in with Authentik inside the app', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(
                'Turn on for apps with a "Log in with Authentik" button (e.g. Nextcloud). Apps behind the Authentik gate are detected automatically.',
                style: TextStyle(color: c.muted, fontSize: 13),
              ),
            ),
            const SizedBox(height: 8),
            label('Order'),
            SizedBox(
              width: 140,
              child: TextFormField(
                controller: _sort,
                keyboardType: const TextInputType.numberWithOptions(signed: true),
                validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'Whole number' : null,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton(onPressed: _saving ? null : _save, child: Text(editing ? 'Save changes' : 'Add link')),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Categories ----------------

class _CategoriesTab extends StatefulWidget {
  const _CategoriesTab({required this.data, required this.run});
  final AdminData data;
  final _Run run;
  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    final c = context.hub;
    return _Page(children: [
      Panel(
        child: Column(children: [
          for (final cat in widget.data.categories)
            _CategoryRow(
              key: ValueKey('cat-${cat.id}-${cat.name}-${cat.sort}'),
              category: cat,
              count: widget.data.links.where((l) => l.categoryId == cat.id).length,
              onSave: (name, sort) => widget.run(() => api.put('/api/admin/categories/${cat.id}', {'name': name, 'sort': sort}), 'Category saved'),
              onDelete: () async {
                if (await confirm(context, 'Delete category “${cat.name}”?')) {
                  await widget.run(() => api.delete('/api/admin/categories/${cat.id}'), 'Category deleted');
                }
              },
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(controller: _add, maxLength: 60, decoration: const InputDecoration(hintText: 'New category', counterText: '')),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                if (_add.text.trim().isEmpty) return;
                if (await widget.run(() => api.post('/api/admin/categories', {'name': _add.text}), 'Category added')) _add.clear();
              },
              child: const Text('Add'),
            ),
          ]),
          const SizedBox(height: 8),
          Text('Order: lower numbers show first. A category can be deleted once it has no links.', style: TextStyle(color: c.muted, fontSize: 13)),
        ]),
      ),
    ]);
  }
}

class _CategoryRow extends StatefulWidget {
  const _CategoryRow({super.key, required this.category, required this.count, required this.onSave, required this.onDelete});
  final Category category;
  final int count;
  final Future<bool> Function(String name, String sort) onSave;
  final VoidCallback onDelete;
  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
  late final _name = TextEditingController(text: widget.category.name);
  late final _sort = TextEditingController(text: '${widget.category.sort}');

  @override
  void dispose() {
    _name.dispose();
    _sort.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Expanded(child: TextField(controller: _name, decoration: InputDecoration(labelText: 'Name', helperText: '${widget.count} link${widget.count == 1 ? '' : 's'}'))),
        const SizedBox(width: 8),
        SizedBox(width: 76, child: TextField(controller: _sort, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Order', helperText: ''))),
        const SizedBox(width: 6),
        IconButton(tooltip: 'Save ${widget.category.name}', icon: const Icon(Icons.check), onPressed: () => widget.onSave(_name.text, _sort.text)),
        const SizedBox(width: 6),
        IconButton(
          tooltip: widget.count > 0 ? '${widget.count} link(s) still in this category' : 'Delete ${widget.category.name}',
          color: c.danger,
          icon: const Icon(Icons.delete_outline),
          onPressed: widget.count > 0 ? null : widget.onDelete,
        ),
      ]),
    );
  }
}

// ---------------- Branding ----------------

class _BrandingTab extends StatefulWidget {
  const _BrandingTab({required this.data, required this.run, required this.onUploaded});
  final AdminData data;
  final _Run run;
  final Future<void> Function() onUploaded;
  @override
  State<_BrandingTab> createState() => _BrandingTabState();
}

class _BrandingTabState extends State<_BrandingTab> {
  late final _name = TextEditingController(text: widget.data.ministryName);
  late String? _logo = widget.data.logo;
  late String? _coat = widget.data.coatOfArms;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _slot(String title, String hint, String? ref, ValueChanged<String?> set) {
    final c = context.hub;
    final path = iconPath(ref);
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Container(
          height: 96,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(10)),
          child: path == null
              ? const Text('None', style: TextStyle(color: Color(0xFF64748B)))
              : NetImage(path, size: 80, label: '$title preview'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.upload),
            label: const Text('Upload'),
            onPressed: () async {
              final img = await pickAndUpload(context);
              if (img != null) {
                setState(() => set(img.ref));
                if (mounted) showToast(context, 'Image uploaded — tap Save branding to apply');
              }
            },
          ),
          if (ref != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: c.danger),
              onPressed: () => setState(() => set(null)),
              child: const Text('Remove'),
            ),
        ]),
        const SizedBox(height: 6),
        Text(hint, style: TextStyle(color: c.muted, fontSize: 13)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final coat = _slot('Coat of arms', 'Shown at the top of the sign-in screen.', _coat, (v) => _coat = v);
    final logo = _slot('Ministry logo', 'Shown in the top bar and on the sign-in screen.', _logo, (v) => _logo = v);

    return _Page(children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Ministry name', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(controller: _name, maxLength: 120, decoration: const InputDecoration(hintText: 'e.g. Ministry of Digital Transformation')),
          const SizedBox(height: 8),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: coat), const SizedBox(width: 12), Expanded(child: logo)])
          else ...[coat, const SizedBox(height: 12), logo],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () => widget.run(() async {
                await hc.api.put('/api/admin/branding', {'ministryName': _name.text, 'logo': _logo, 'coatOfArms': _coat});
                await hc.loadBranding();
              }, 'Branding saved'),
              child: const Text('Save branding'),
            ),
          ),
        ]),
      ),
    ]);
  }
}

// ---------------- Settings ----------------

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({required this.data, required this.run});
  final AdminData data;
  final _Run run;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    final c = context.hub;
    return _Page(children: [
      Panel(
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show locked services greyed out', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            'Off: users only see services they can open. On: others appear greyed out with name and icon only — the URL is never sent.',
            style: TextStyle(color: c.muted),
          ),
          value: data.showLocked,
          onChanged: (v) => run(() => api.put('/api/admin/settings', {'showLocked': v}), v ? 'Locked services now shown greyed out' : 'Locked services now hidden'),
        ),
      ),
      const SizedBox(height: 24),
      const SectionLabel('Uploaded images'),
      const SizedBox(height: 10),
      if (data.images.isEmpty)
        Text('None yet — upload from a link form or the Branding tab.', style: TextStyle(color: c.muted))
      else
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final img in data.images)
              ListTile(
                leading: IconTile(path: '/icons/${img.id}', name: img.name, size: 40),
                title: Text(img.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${(img.size / 1024).ceil()} KB', style: TextStyle(color: c.muted)),
                trailing: IconButton(
                  tooltip: 'Delete ${img.name}',
                  color: c.danger,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, 'Delete image “${img.name}”?')) {
                      await run(() => api.delete('/api/admin/icons/${img.id}'), 'Image deleted');
                    }
                  },
                ),
              ),
          ]),
        ),
    ]);
  }
}
