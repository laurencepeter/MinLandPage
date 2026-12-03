// Plain data classes mirroring the hub API.

List<String> _strings(dynamic v) => v is List ? v.whereType<String>().toList() : const [];
int _int(dynamic v) => v is int ? v : int.tryParse('$v') ?? 0;

class Me {
  Me({required this.name, required this.email, required this.groups, required this.isAdmin});
  factory Me.fromJson(Map<String, dynamic> j) =>
      Me(name: j['name'] as String? ?? 'User', email: j['email'] as String? ?? '', groups: _strings(j['groups']), isAdmin: j['isAdmin'] == true);

  final String name;
  final String email;
  final List<String> groups;
  final bool isAdmin;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

class Category {
  Category({required this.id, required this.name, required this.sort});
  factory Category.fromJson(Map<String, dynamic> j) => Category(id: _int(j['id']), name: j['name'] as String? ?? '', sort: _int(j['sort']));
  final int id;
  final String name;
  final int sort;
}

/// Result of the server's periodic check of a service.
class LinkStatus {
  LinkStatus({required this.online, required this.protection, this.httpStatus, this.error, this.latencyMs, this.checkedAt});
  factory LinkStatus.fromJson(Map<String, dynamic> j) => LinkStatus(
        online: j['online'] == true,
        // Admin payload has `protection`; user payload only a `protected` flag.
        protection: j['protection'] as String? ?? (j['protected'] == true ? 'protected' : 'unknown'),
        httpStatus: j['httpStatus'] as int?,
        error: j['error'] as String?,
        latencyMs: j['latencyMs'] as int?,
        checkedAt: j['checkedAt'] as int?,
      );

  final bool online;
  /// authentik (gate detected) · in-app (app signs in with Authentik) · protected · unprotected · unknown
  final String protection;
  final int? httpStatus;
  final String? error;
  final int? latencyMs;
  final int? checkedAt;

  bool get isProtected => protection == 'authentik' || protection == 'in-app' || protection == 'protected';
  bool get isUnprotected => protection == 'unprotected';
}

class HubLink {
  HubLink({
    required this.id,
    required this.name,
    required this.description,
    required this.url,
    required this.categoryId,
    required this.icon,
    required this.groups,
    required this.sort,
    required this.locked,
    this.ssoInApp = false,
    this.status,
  });
  factory HubLink.fromJson(Map<String, dynamic> j) => HubLink(
        id: _int(j['id']),
        name: j['name'] as String? ?? '',
        description: j['description'] as String? ?? '',
        url: j['url'] as String? ?? '',
        categoryId: _int(j['categoryId']),
        icon: j['icon'] as String?,
        groups: _strings(j['groups']),
        sort: _int(j['sort']),
        locked: j['locked'] == true,
        ssoInApp: j['ssoInApp'] == true,
        status: j['status'] is Map ? LinkStatus.fromJson((j['status'] as Map).cast<String, dynamic>()) : null,
      );

  final int id;
  final String name;
  final String description;
  final String url;
  final int categoryId;
  final String? icon;
  final List<String> groups;
  final int sort;
  final bool locked;
  final bool ssoInApp;
  final LinkStatus? status;

  String get host => Uri.tryParse(url)?.host ?? '';
}

class LinksData {
  LinksData({required this.categories, required this.links});
  factory LinksData.fromJson(Map<String, dynamic> j) => LinksData(
        categories: [for (final c in (j['categories'] as List? ?? [])) Category.fromJson(c as Map<String, dynamic>)],
        links: [for (final l in (j['links'] as List? ?? [])) HubLink.fromJson(l as Map<String, dynamic>)],
      );
  final List<Category> categories;
  final List<HubLink> links;
}

/// Public branding (login page + top bar).
class Branding {
  const Branding({this.ministryName = '', this.logo = false, this.coatOfArms = false, this.version = 0});
  factory Branding.fromJson(Map<String, dynamic> j) =>
      Branding(ministryName: j['ministryName'] as String? ?? '', logo: j['logo'] == true, coatOfArms: j['coatOfArms'] == true, version: _int(j['v']));

  final String ministryName;
  final bool logo;
  final bool coatOfArms;
  final int version;

  String? get logoPath => logo ? '/brand/logo?v=$version' : null;
  String? get coatPath => coatOfArms ? '/brand/coat-of-arms?v=$version' : null;
}

class UploadedImage {
  UploadedImage({required this.id, required this.name, required this.size});
  factory UploadedImage.fromJson(Map<String, dynamic> j) => UploadedImage(id: _int(j['id']), name: j['name'] as String? ?? 'image', size: _int(j['size']));
  final int id;
  final String name;
  final int size;
  String get ref => 'upload:$id';
}

class AdminData {
  AdminData({
    required this.links,
    required this.categories,
    required this.images,
    required this.builtinIcons,
    required this.showLocked,
    required this.ministryName,
    required this.logo,
    required this.coatOfArms,
  });
  factory AdminData.fromJson(Map<String, dynamic> j) {
    final b = (j['branding'] as Map?)?.cast<String, dynamic>() ?? {};
    return AdminData(
      links: [for (final l in (j['links'] as List? ?? [])) HubLink.fromJson(l as Map<String, dynamic>)],
      categories: [for (final c in (j['categories'] as List? ?? [])) Category.fromJson(c as Map<String, dynamic>)],
      images: [for (final i in (j['icons'] as List? ?? [])) UploadedImage.fromJson(i as Map<String, dynamic>)],
      builtinIcons: _strings(j['builtinIcons']),
      showLocked: (j['settings'] as Map?)?['showLocked'] == true,
      ministryName: b['ministryName'] as String? ?? '',
      logo: b['logo'] as String?,
      coatOfArms: b['coatOfArms'] as String?,
    );
  }

  final List<HubLink> links;
  final List<Category> categories;
  final List<UploadedImage> images;
  final List<String> builtinIcons;
  final bool showLocked;
  final String ministryName;
  final String? logo;
  final String? coatOfArms;
}

/// Maps an icon reference to a server path: built-in "nginx.svg" or uploaded "upload:12".
String? iconPath(String? icon) {
  if (icon == null || icon.isEmpty) return null;
  final m = RegExp(r'^upload:(\d+)$').firstMatch(icon);
  if (m != null) return '/icons/${m.group(1)}';
  return RegExp(r'^[a-z0-9-]+\.svg$').hasMatch(icon) ? '/hub-static/icons/$icon' : null;
}
