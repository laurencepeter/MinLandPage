import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../controller.dart';
import '../theme.dart';

/// Loads an image from the hub (with auth headers on mobile) and renders SVG or bitmap.
class NetImage extends StatelessWidget {
  const NetImage(this.path, {super.key, required this.size, this.auth = true, this.label, this.fallback});

  final String? path;
  final double size;
  final bool auth;
  final String? label;
  final Widget? fallback;

  static final Map<String, Future<Uint8List?>> _cache = {};
  static void evictAll() => _cache.clear();

  static bool _isSvg(Uint8List b) {
    var i = 0;
    if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) i = 3;
    while (i < b.length && (b[i] == 0x20 || b[i] == 0x0A || b[i] == 0x0D || b[i] == 0x09)) {
      i++;
    }
    return i < b.length && b[i] == 0x3C; // '<'
  }

  @override
  Widget build(BuildContext context) {
    final p = path;
    final empty = fallback ?? SizedBox.square(dimension: size);
    if (p == null) return empty;
    final api = AppScope.of(context).api;
    final future = _cache.putIfAbsent(p, () => api.bytes(p, auth: auth));
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) {
          if (snap.connectionState == ConnectionState.done) _cache.remove(p); // retry next build
          return empty;
        }
        final img = _isSvg(bytes)
            ? SvgPicture.memory(bytes, width: size, height: size, fit: BoxFit.contain)
            : Image.memory(bytes, width: size, height: size, fit: BoxFit.contain, gaplessPlayback: true);
        return label == null ? ExcludeSemantics(child: img) : Semantics(image: true, label: label, child: ExcludeSemantics(child: img));
      },
    );
  }
}

/// Rounded light tile holding a service icon, or the first letter when there's no icon.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.path, required this.name, this.size = 48, this.greyscale = false});

  final String? path;
  final String name;
  final double size;
  final bool greyscale;

  @override
  Widget build(BuildContext context) {
    final c = context.hub;
    final letter = Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * .38, color: const Color(0xFF475569)),
    );
    Widget child = NetImage(path, size: size * .58, fallback: Center(child: letter));
    if (greyscale) {
      child = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          .2126, .7152, .0722, 0, 0, //
          .2126, .7152, .0722, 0, 0,
          .2126, .7152, .0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      );
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(size * .25)),
        child: child,
      ),
    );
  }
}
