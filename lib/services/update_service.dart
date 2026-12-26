import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'system_channel.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  needsPermission,
  downloading,
  installing,
  failed,
}

class UpdateState {
  const UpdateState(
    this.phase, {
    this.version,
    this.progress = 0,
    this.message,
    this.notes,
  });

  final UpdatePhase phase;

  /// The new version, e.g. '1.1.2' (set when one is available).
  final String? version;
  final double progress; // 0..1 while downloading
  final String? message;

  /// A few lines about what is new, when the release has them.
  final String? notes;

  /// A check or an update is in progress.
  bool get busy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;
}

/// Looks for a newer GitHub release and installs it from inside the app.
///
/// Android always asks the user to confirm installing an app that did not
/// come from the Play Store, and shows a "install unknown apps" switch for
/// this app the first time. Everything else is automatic: download, install,
/// and reopening the app afterwards.
class UpdateService {
  static const _api =
      'https://api.github.com/repos/YahiaMohamad/adhan/releases/latest';

  static const _page = 'https://github.com/YahiaMohamad/adhan/releases/latest';

  static final ValueNotifier<UpdateState> state =
      ValueNotifier(const UpdateState(UpdatePhase.idle));

  static String? _apkUrl;
  static DateTime? _lastCheck;
  static bool _wired = false;

  static void _wire() {
    if (_wired) return;
    _wired = true;
    SystemChannel.onInstallFailed.listen((msg) {
      state.value = UpdateState(UpdatePhase.failed, message: msg);
    });
  }

  /// Up to four plain lines from the release text.
  static String? _notes(String? body) {
    if (body == null) return null;
    final lines = body
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'^[\s#*>\-•]+'), '').replaceAll('**', '').trim())
        .where((l) => l.isNotEmpty && !l.startsWith('http') && !l.toLowerCase().contains('sha256'))
        .take(4)
        .toList();
    return lines.isEmpty ? null : lines.join('\n');
  }

  /// The version the user chose to update later (this launch only).
  static final ValueNotifier<String?> postponed = ValueNotifier(null);

  /// '1.10.2' -> [1, 10, 2]; anything unreadable -> null.
  static List<int>? _parse(String v) {
    final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
    if (m == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }

  static bool _newer(List<int> a, List<int> b) {
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static String _assetSuffix(String abi) {
    if (abi.startsWith('arm64')) return 'arm64';
    if (abi.startsWith('armeabi')) return 'arm32';
    if (abi.startsWith('x86_64')) return 'x86_64';
    return 'arm64';
  }

  /// The newest release: from GitHub's API, or, if that is rate-limited, from
  /// the redirect of the "latest release" page (which has no such limit).
  static Future<({String tag, String url, String? notes})> _latest(String suffix) async {
    try {
      final r = await http.get(
        Uri.parse(_api),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final j = json.decode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      String? url;
      for (final a in (j['assets'] as List? ?? const [])) {
        final name = (a as Map)['name'] as String? ?? '';
        if (name.endsWith('-$suffix.apk')) {
          url = a['browser_download_url'] as String?;
        }
      }
      if (url == null) throw Exception('no apk for $suffix');
      return (tag: (j['tag_name'] as String?) ?? '', url: url, notes: _notes(j['body'] as String?));
    } catch (_) {
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(_page))..followRedirects = false;
        final res = await client.send(req).timeout(const Duration(seconds: 15));
        final tag = (res.headers['location'] ?? '').split('/').last;
        if (_parse(tag) == null) throw Exception('redirect');
        return (
          tag: tag,
          url: 'https://github.com/YahiaMohamad/adhan/releases/download/'
              '$tag/adhan-$tag-$suffix.apk',
          notes: null,
        );
      } finally {
        client.close();
      }
    }
  }

  /// Asks GitHub whether a newer release exists.
  /// [manual]: the user pressed the button, so say so when it fails or when
  /// there is nothing new. A quiet check at launch shows nothing in those cases.
  static Future<void> check({bool manual = false}) async {
    _wire();
    if (state.value.busy || state.value.phase == UpdatePhase.needsPermission) {
      return;
    }
    if (!manual &&
        _lastCheck != null &&
        DateTime.now().difference(_lastCheck!) < const Duration(minutes: 15)) {
      return;
    }
    _lastCheck = DateTime.now();
    final before = state.value;
    if (manual) state.value = const UpdateState(UpdatePhase.checking);

    try {
      final local = _parse(await SystemChannel.appVersion());
      if (local == null) throw Exception('version');
      final suffix = _assetSuffix(await SystemChannel.deviceAbi());
      final latest = await _latest(suffix);
      final remote = _parse(latest.tag);
      if (remote == null) throw Exception('version');

      if (!_newer(remote, local)) {
        _apkUrl = null;
        state.value = manual
            ? const UpdateState(UpdatePhase.upToDate)
            : const UpdateState(UpdatePhase.idle);
        return;
      }

      _apkUrl = latest.url;
      state.value = UpdateState(UpdatePhase.available,
          version: remote.join('.'), notes: latest.notes);
    } catch (_) {
      // A quiet check never bothers the user; a manual one explains.
      state.value = manual
          ? const UpdateState(UpdatePhase.failed,
              message: 'مقدرتش أدوّر على تحديث. اتأكد من النت وجرّب تاني.')
          : before;
    }
  }

  /// Downloads the new version, installs it, and the app reopens by itself.
  static Future<void> install() async {
    _wire();
    final version = state.value.version;
    final url = _apkUrl;
    if (url == null || version == null) {
      await check(manual: true);
      if (_apkUrl == null) return;
      return install();
    }
    if (state.value.phase == UpdatePhase.downloading ||
        state.value.phase == UpdatePhase.installing) {
      return;
    }

    // First time only: Android needs "install unknown apps" switched on for
    // this app. Open that exact screen; the update continues when the user
    // comes back (see onResume).
    if (!await SystemChannel.canInstallPackages()) {
      state.value = UpdateState(UpdatePhase.needsPermission, version: version);
      await SystemChannel.openInstallSettings();
      return;
    }

    File? file;
    try {
      state.value =
          UpdateState(UpdatePhase.downloading, version: version, progress: 0);
      final dir = await getTemporaryDirectory();
      file = File('${dir.path}/adhan-update.apk');
      if (await file.exists()) await file.delete();

      final client = http.Client();
      try {
        final response = await client
            .send(http.Request('GET', Uri.parse(url)))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw Exception('HTTP ${response.statusCode}');
        }
        final total = response.contentLength ?? 0;
        var received = 0;
        final sink = file.openWrite();
        try {
          await for (final chunk in response.stream) {
            sink.add(chunk);
            received += chunk.length;
            if (total > 0) {
              state.value = UpdateState(UpdatePhase.downloading,
                  version: version, progress: received / total);
            }
          }
        } finally {
          await sink.close();
        }
        if (total > 0 && received != total) throw Exception('incomplete');
      } finally {
        client.close();
      }

      state.value = UpdateState(UpdatePhase.installing, version: version);
      final queued = await SystemChannel.installApk(file.path);
      if (!queued) {
        state.value = const UpdateState(UpdatePhase.failed,
            message: 'الموبايل رفض يبدأ التثبيت. جرّب تاني.');
      }
      // Otherwise Android takes over: it asks for a tap if it needs one,
      // replaces the app, and AppUpdatedReceiver reopens it.
    } catch (_) {
      state.value = const UpdateState(UpdatePhase.failed,
          message: 'التحميل فشل. اتأكد من النت وجرّب تاني.');
      try {
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  /// Called whenever the app comes back to the foreground: carries on with an
  /// update that was waiting for the "install unknown apps" switch, otherwise
  /// does a quiet check (at most one every 15 minutes).
  static Future<void> onResume() async {
    if (state.value.phase == UpdatePhase.needsPermission) {
      if (await SystemChannel.canInstallPackages()) {
        await install();
      }
      return;
    }
    await check();
  }
}
