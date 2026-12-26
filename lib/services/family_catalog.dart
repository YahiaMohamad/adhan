import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// One of our other apps, as listed in the shared catalog (apps.json).
class FamilyApp {
  FamilyApp.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        tagline = j['tagline'] as String? ?? '',
        description = j['description'] as String? ?? '',
        icon = j['icon'] as String? ?? '',
        screenshots = [...(j['screenshots'] as List? ?? const []).cast<String>()],
        apk = j['apk'] as String,
        visible = j['visible'] as bool? ?? true;

  final String id, name, tagline, description, icon, apk;
  final List<String> screenshots;
  final bool visible;
}

class Catalog {
  const Catalog(this.publisher, this.about, this.apps);
  final String publisher, about;
  final List<FamilyApp> apps;
}

/// The catalog is read from the net and kept; a copy ships inside the app so
/// the page works offline from the first launch.
class FamilyCatalog {
  static const ownId = 'com.salahpath.app.adhan';
  static const _base =
      'https://raw.githubusercontent.com/YahiaMohamad/tathbeet/main/catalog/';

  static Catalog parse(String text) {
    final root = jsonDecode(text) as Map<String, dynamic>;
    final pub = root['publisher'] as Map<String, dynamic>;
    final apps = [
      for (final a in root['apps'] as List)
        FamilyApp.fromJson(a as Map<String, dynamic>)
    ].where((a) => a.visible && a.id != ownId).toList();
    return Catalog(
        pub['name'] as String? ?? '', pub['about'] as String? ?? '', apps);
  }

  static Future<File> _cached(String path) async =>
      File('${(await getApplicationSupportDirectory()).path}/catalog/$path');

  /// Last downloaded copy, else the bundled one.
  static Future<Catalog> local() async {
    try {
      final f = await _cached('apps.json');
      if (await f.exists()) return parse(await f.readAsString());
    } catch (_) {}
    return parse(await rootBundle.loadString('assets/catalog/apps.json'));
  }

  static Future<List<int>> _download(String path) async {
    final r = await http
        .get(Uri.parse('$_base$path'))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    return r.bodyBytes;
  }

  static Future<void> _save(String path, List<int> bytes) async {
    final f = await _cached(path);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
  }

  static Future<Catalog?> refresh() async {
    try {
      final bytes = await _download('apps.json');
      final c = parse(utf8.decode(bytes));
      await _save('apps.json', bytes);
      return c;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> image(String path) async {
    if (path.isEmpty || path.contains('..')) return null;
    try {
      final f = await _cached(path);
      if (await f.exists()) return await f.readAsBytes();
      final bytes = await _download(path);
      await _save(path, bytes);
      return Uint8List.fromList(bytes);
    } catch (_) {
      try {
        return (await rootBundle.load('assets/catalog/$path'))
            .buffer
            .asUint8List();
      } catch (_) {
        return null;
      }
    }
  }
}
