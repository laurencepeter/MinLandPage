import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// Thin JSON client for the hub server. On web the browser attaches the session cookie;
/// on mobile [authHeaders] supplies `Authorization: Bearer …`.
class HubApi {
  HubApi(this.base);

  final Uri base;
  final http.Client _client = http.Client();
  Future<Map<String, String>> Function()? authHeaders;
  void Function()? onUnauthorized;

  Uri url(String path) => base.resolve(path.startsWith('/') ? path.substring(1) : path);

  Future<dynamic> get(String path, {bool quiet401 = false}) => _send('GET', path, quiet401: quiet401);
  Future<dynamic> post(String path, [Object? json]) => _send('POST', path, json: json);
  Future<dynamic> put(String path, Object? json) => _send('PUT', path, json: json);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> upload(String name, Uint8List bytes) async =>
      (await _send('POST', '/api/admin/icons?name=${Uri.encodeQueryComponent(name)}', body: bytes)) as Map<String, dynamic>;

  /// Raw bytes for images (icons, branding). Returns null on any failure.
  Future<Uint8List?> bytes(String path, {bool auth = true}) async {
    try {
      final headers = auth && authHeaders != null ? await authHeaders!() : <String, String>{};
      final res = await _client.get(url(path), headers: headers);
      return res.statusCode == 200 ? res.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> _send(String method, String path, {Object? json, Uint8List? body, bool quiet401 = false}) async {
    final req = http.Request(method, url(path));
    req.headers['Accept'] = 'application/json';
    if (authHeaders != null) req.headers.addAll(await authHeaders!());
    if (json != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(json);
    } else if (body != null) {
      req.headers['Content-Type'] = 'application/octet-stream';
      req.bodyBytes = body;
    }

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req));
    } catch (_) {
      throw ApiException(0, 'Can\'t reach the hub. Check your connection.');
    }

    if (res.statusCode == 401) {
      if (!quiet401) onUnauthorized?.call();
      throw ApiException(401, 'Your session has ended. Please sign in again.');
    }
    dynamic data;
    if (res.body.isNotEmpty) {
      try {
        data = jsonDecode(res.body);
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 400) {
      final msg = data is Map && data['error'] is String ? data['error'] as String : 'Request failed (${res.statusCode})';
      throw ApiException(res.statusCode, msg);
    }
    return data;
  }
}
