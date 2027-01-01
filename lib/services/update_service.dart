import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'apk_download.dart';
import 'prayer_calculator.dart';
import 'system_channel.dart';
import 'time_service.dart';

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

/// A build described by the latest.json file next to its APK.
class BuildInfo {
  const BuildInfo(
      this.versionCode, this.versionName, this.url, this.sha256, this.notes);
  final int versionCode;
  final String versionName, url, sha256;
  final String? notes;

  /// Null for anything that is not a build of this repository.
  static BuildInfo? parse(String raw) {
    try {
      final j = json.decode(raw) as Map<String, dynamic>;
      final url = Uri.parse(j['apkUrl'] as String).toString();
      if (!url.startsWith('https://github.com/YahiaMohamad/adhan/')) {
        return null;
      }
      return BuildInfo(j['versionCode'] as int, j['versionName'] as String, url,
          j['sha256'] as String, j['notes_ar'] as String?);
    } catch (_) {
      return null;
    }
  }
}

/// Looks for a newer GitHub release and installs it from inside the app.
///
/// The first time, Android shows an "install unknown apps" switch for this
/// app. From Android 12 an app may then replace itself with no confirmation
/// screen; older phones still ask for one tap.
class UpdateService {
  static const _api =
      'https://api.github.com/repos/YahiaMohamad/adhan/releases/latest';

  static const _page = 'https://github.com/YahiaMohamad/adhan/releases/latest';

  static final ValueNotifier<UpdateState> state =
      ValueNotifier(const UpdateState(UpdatePhase.idle));

  static const _downloads =
      'https://github.com/YahiaMohamad/adhan/releases';

  static String? _apkUrl;
  static String? _sha256;

  /// Test hooks.
  static http.Client Function() newClient = http.Client.new;
  static bool Function() adhanIsNear = _adhanIsNear;

  static const _betaKey = 'beta_updates';

  /// Trial builds, before everyone else gets them. Off unless switched on.
  static Future<bool> beta() async =>
      (await SharedPreferences.getInstance()).getBool(_betaKey) ?? false;

  static Future<void> setBeta(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_betaKey, on);
    // What was found for the other choice no longer holds.
    _apkUrl = null;
    _sha256 = null;
    _lastCheck = null;
    if (!state.value.busy) state.value = const UpdateState(UpdatePhase.idle);
  }

  static Future<BuildInfo?> _buildInfo(String url) async {
    final client = newClient();
    try {
      final r = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200
          ? BuildInfo.parse(utf8.decode(r.bodyBytes))
          : null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// Updating closes the app, so not with the adhan about to ring or ringing.
  static bool nearAdhan(DateTime now, DateTime previous, DateTime next) =>
      next.difference(now) < const Duration(minutes: 3) ||
      now.difference(previous) < const Duration(minutes: 5);

  static bool _adhanIsNear() {
    final d = PrayerCalculator.today();
    return nearAdhan(TimeService.now(), d.prevAt, d.nextAt);
  }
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

  /// Every release carries this one file, for every phone.
  static const _asset = 'miqat.apk';

  /// The newest release: from GitHub's API, or, if that is rate-limited, from
  /// the redirect of the "latest release" page (which has no such limit).
  static Future<({String tag, String url, String? notes})> _latest() async {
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
        if (name == _asset) {
          url = a['browser_download_url'] as String?;
        }
      }
      if (url == null) throw Exception('no apk');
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
              '$tag/$_asset',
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
      final code = await SystemChannel.installedVersion(_ownId);
      final public =
          await _buildInfo('$_downloads/latest/download/latest.json');
      final trial = await beta()
          ? await _buildInfo('$_downloads/download/beta/latest.json')
          : null;
      // Whichever is newer of the release and the build being tried.
      var best = public;
      if (trial != null &&
          (best == null || trial.versionCode > best.versionCode)) {
        best = trial;
      }
      if (best != null && code > 0 && best.versionCode > code) {
        _apkUrl = best.url;
        _sha256 = best.sha256;
        state.value = UpdateState(UpdatePhase.available,
            version: best.versionName, notes: _notes(best.notes));
        return;
      }
      if (public != null && code > 0) {
        _apkUrl = null;
        state.value = manual
            ? const UpdateState(UpdatePhase.upToDate)
            : const UpdateState(UpdatePhase.idle);
        return;
      }

      // A release from before latest.json: compare the version names.
      final local = _parse(await SystemChannel.appVersion());
      if (local == null) throw Exception('version');
      final latest = await _latest();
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
      _sha256 = null;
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

  static const _ownId = 'com.salahpath.app.adhan';

  /// Downloads the new version and installs it over this one.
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

      final client = newClient();
      try {
        await downloadApk(client, url, file, onProgress: (p) {
          state.value = UpdateState(UpdatePhase.downloading,
              version: version, progress: p);
        });
      } finally {
        client.close();
      }

      final sha = _sha256;
      if (sha != null &&
          (await sha256.bind(file.openRead()).first).toString() !=
              sha.toLowerCase()) {
        throw const HttpException('checksum');
      }
      if (await SystemChannel.apkPackage(file.path) != _ownId) {
        throw const HttpException('package');
      }
      if (adhanIsNear()) {
        await file.delete();
        state.value = const UpdateState(UpdatePhase.failed,
            message: 'الأذان قرّب. حدّث بعده بكام دقيقة.');
        return;
      }

      state.value = UpdateState(UpdatePhase.installing, version: version);
      // Time to read that the app is about to close.
      await Future<void>.delayed(const Duration(seconds: 2));
      final queued = await SystemChannel.installApk(file.path);
      if (!queued) {
        state.value = const UpdateState(UpdatePhase.failed,
            message: 'الموبايل رفض يبدأ التثبيت. جرّب تاني.');
      }
      // Otherwise Android takes over: it asks for a tap if it needs one,
      // replaces the app, and AppUpdatedReceiver reopens it.
    } catch (_) {
      state.value = const UpdateState(UpdatePhase.failed,
          message: 'التنزيل ماكملش. جرّب تاني.');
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
