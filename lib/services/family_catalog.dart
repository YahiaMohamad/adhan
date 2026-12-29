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

/// The latest published release of one of our apps (versions.json).
class AppVersion {
  const AppVersion(this.versionCode, this.url, this.sha256);

  final int versionCode;
  final String url, sha256;

  static const _ours = 'https://github.com/YahiaMohamad/';

  /// Keyed by package name. Entries that are not from our own repositories are
  /// left out; anything unreadable gives an empty map.
  static Map<String, AppVersion> parse(String raw) {
    final out = <String, AppVersion>{};
    try {
      (jsonDecode(raw) as Map<String, dynamic>).forEach((id, v) {
        if (v is! Map) return;
        final code = v['versionCode'], url = v['url'], sha = v['sha256'];
        if (code is! int || url is! String || sha is! String) return;
        // Uri folds "..", so a path cannot climb out of our account.
        final u = Uri.tryParse(url)?.toString();
        if (u == null || !u.startsWith(_ours)) return;
        out[id] = AppVersion(code, u, sha);
      });
    } catch (_) {
      return {};
    }
    return out;
  }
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
      'https://raw.githubusercontent.com/YahiaMohamad/android-apps/main/';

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

  /// Read and cached like apps.json. Empty when it was never reached.
  static Future<Map<String, AppVersion>> localVersions() async {
    try {
      final f = await _cached('versions.json');
      if (await f.exists()) return AppVersion.parse(await f.readAsString());
    } catch (_) {}
    return {};
  }

  static Future<Map<String, AppVersion>?> refreshVersions() async {
    try {
      final bytes = await _download('versions.json');
      final v = AppVersion.parse(utf8.decode(bytes));
      if (v.isEmpty) return null;
      await _save('versions.json', bytes);
      return v;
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
