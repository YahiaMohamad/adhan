import 'dart:convert';
import 'dart:async';

import 'package:flutter/services.dart';

/// Small native bridge (see MainActivity.kt). Every call fails soft.
class SystemChannel {
  static const _ch = MethodChannel('adhan/system');

  static final StreamController<void> _previewEnded =
      StreamController<void>.broadcast();
  static final StreamController<String> _installFailed =
      StreamController<String>.broadcast();
  static final StreamController<({String package, String? message})>
      _familyInstall = StreamController.broadcast();
  static final StreamController<void> _volumeKey =
      StreamController<void>.broadcast();
  static bool _wired = false;

  /// A volume key was pressed while the adhan was ringing on screen.
  static Stream<void> get onVolumeKey {
    _wire();
    return _volumeKey.stream;
  }

  /// While true, the native side turns volume keys into [onVolumeKey].
  static Future<void> setRinging(bool value) async {
    try {
      await _ch.invokeMethod('setRinging', value);
    } catch (_) {}
  }

  /// The installer refused or cancelled an in-app update (Arabic reason).
  static Stream<String> get onInstallFailed {
    _wire();
    return _installFailed.stream;
  }

  /// How installing one of our other apps ended; [message] is null on success.
  static Stream<({String package, String? message})> get onFamilyInstall {
    _wire();
    return _familyInstall.stream;
  }

  /// Fires when a preview finishes on its own (or fails after starting).
  static Stream<void> get onPreviewEnded {
    _wire();
    return _previewEnded.stream;
  }

  static void _wire() {
    if (_wired) return;
    _wired = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'previewEnded') _previewEnded.add(null);
      if (call.method == 'volumeKey') _volumeKey.add(null);
      if (call.method == 'familyInstall') {
        final m = call.arguments as Map;
        _familyInstall.add((
          package: m['package'] as String,
          message: m['message'] as String?,
        ));
      }
      if (call.method == 'installFailed') {
        _installFailed.add((call.arguments as String?) ?? 'التثبيت منفعش.');
      }
    });
  }

  /// Milliseconds since boot, including deep sleep. Not affected by the user
  /// changing the clock.
  static Future<int?> elapsedRealtime() async {
    try {
      return await _ch.invokeMethod<int>('elapsedRealtime');
    } catch (_) {
      return null;
    }
  }

  /// Increases by one on every boot; null if unknown.
  static Future<int?> bootCount() async {
    try {
      final v = await _ch.invokeMethod<int>('bootCount');
      return (v == null || v < 0) ? null : v;
    } catch (_) {
      return null;
    }
  }

  /// With Do-Not-Disturb access granted, makes sure the DND policy lets
  /// alarms through. Returns true when alarms will pass DND.
  static Future<bool> allowAlarmsInDnd() async {
    try {
      return await _ch.invokeMethod<bool>('allowAlarmsInDnd') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// The alarm volume, 0.0 .. 1.0 — the volume the adhan will have.
  /// Reading it never changes it. Null if unknown.
  static Future<double?> alarmVolume() async {
    try {
      final m = await _ch.invokeMapMethod<String, int>('alarmVolume');
      if (m == null) return null;
      final max = m['max'] ?? 0;
      if (max <= 0) return null;
      return ((m['current'] ?? 0) / max).clamp(0.0, 1.0);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> openSoundSettings() async {
    try {
      return await _ch.invokeMethod<bool>('openSoundSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// False only on Android 14+ when the user has switched the screen-on
  /// notification off for this app.
  static Future<bool> fullScreenIntentGranted() async {
    try {
      return await _ch.invokeMethod<bool>('fullScreenIntentGranted') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> openFullScreenIntentSettings() async {
    try {
      return await _ch.invokeMethod<bool>('openFullScreenIntentSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Plays [source] (a file path or an https URL) on the alarm stream.
  /// True once it has started.
  static Future<bool> previewStart(String source) async {
    _wire();
    try {
      return await _ch.invokeMethod<bool>('previewStart', {'source': source}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> previewStop() async {
    try {
      await _ch.invokeMethod<bool>('previewStop');
    } catch (_) {}
  }

  // ---- In-app update ----

  static Future<String> appVersion() async {
    try {
      return await _ch.invokeMethod<String>('appVersion') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Whether Android lets this app install updates ("install unknown apps").
  static Future<bool> canInstallPackages() async {
    try {
      return await _ch.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openInstallSettings() async {
    try {
      return await _ch.invokeMethod<bool>('openInstallSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Hands the APK at [path] to Android's installer. True once it is queued.
  /// [package] is set when the file is one of our other apps.
  static Future<bool> installApk(String path, {String? package}) async {
    _wire();
    try {
      return await _ch.invokeMethod<bool>(
              'installApk', {'path': path, 'package': package}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// The phone maker's auto-start screen (Infinix/Tecno/Xiaomi/Oppo/...),
  /// or the app's details page when this phone has none.
  static Future<bool> openAutoStart() => _bool('openAutoStart');
  static Future<bool> openCleanWhitelist() => _bool('openCleanWhitelist');
  static Future<bool> openAppDetails() => _bool('openAppDetails');
  static Future<bool> openBatteryList() => _bool('openBatteryList');

  /// The quiet "app is running" service that keeps the process alive.
  static Future<bool> keepAliveOn() => _bool('keepAliveOn', false);
  static Future<bool> keepAliveSync() => _bool('keepAliveSync', false);
  static Future<void> setKeepAlive(bool on) async {
    try {
      await _ch.invokeMethod('setKeepAlive', on);
    } catch (_) {}
  }

  static Future<bool> _bool(String method, [bool fallback = false]) async {
    try {
      return (await _ch.invokeMethod<bool>(method)) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  /// The on-phone diagnostic log (why the app was closed, when adhans rang).
  static Future<String> diagReport() async {
    try {
      return (await _ch.invokeMethod<String>('diagReport')) ?? '';
    } catch (_) {
      return 'مفيش سجل.';
    }
  }

  static Future<void> diagClear() async {
    try {
      await _ch.invokeMethod('diagClear');
    } catch (_) {}
  }

  /// Re-arms the in-service backup trigger from the stored adhan list.
  static Future<void> armBackup() async {
    try {
      await _ch.invokeMethod('armBackup');
    } catch (_) {}
  }

  /// Places the next adhans in the phone's own Clock app (never frozen).
  static Future<void> syncClockAlarms(
      List<Map<String, Object>> items, String? normal, String? fajr) async {
    try {
      await _ch.invokeMethod('syncClockAlarms', {'items': items, 'normal': normal, 'fajr': fajr});
    } catch (_) {}
  }


  /// The coming prayer times, for the next-prayer notification and widget.
  static Future<void> setSchedule(String json) async {
    try {
      await _ch.invokeMethod('setSchedule', json);
    } catch (_) {}
  }

  /// 0 off, 1 silent, 2 birdsong.
  static Future<int> sunriseMode() async {
    try {
      return await _ch.invokeMethod<int>('sunriseMode') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setSunriseMode(int mode) async {
    try {
      await _ch.invokeMethod('setSunriseMode', mode);
      if (mode == 2) await _ch.invokeMethod('sunriseSample');
    } catch (_) {}
  }

  static Future<bool> nextNotifOn() => _bool('nextNotifOn', false);
  static Future<void> setNextNotif(bool on) async {
    try {
      await _ch.invokeMethod('setNextNotif', on);
    } catch (_) {}
  }

  /// Asks Android to add the widget to the home screen. False when the
  /// launcher cannot do it from inside the app.
  static Future<bool> pinWidget() => _bool('pinWidget');

  /// The installed versionCode of one of our apps, 0 when it is not there.
  static Future<int> installedVersion(String id) async {
    try {
      return await _ch.invokeMethod<int>('installedVersion', id) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// The package name inside the APK file at [path].
  static Future<String?> apkPackage(String path) async {
    try {
      return await _ch.invokeMethod<String>('apkPackage', path);
    } catch (_) {
      return null;
    }
  }

  static Future<void> openApp(String id) async {
    try {
      await _ch.invokeMethod('openApp', id);
    } catch (_) {}
  }

  static Future<void> openUrl(String url) async {
    try {
      await _ch.invokeMethod('openUrl', url);
    } catch (_) {}
  }

  static Future<Map<String, String>> appInfo() async {
    try {
      return await _ch.invokeMapMethod<String, String>('appInfo') ?? {};
    } catch (_) {
      return {};
    }
  }

  /// A random id shared by our apps on this phone (FamilyId.kt).
  static Future<String> phoneId() async {
    try {
      return await _ch.invokeMethod<String>('phoneId') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Adhan counts kept by the phone side since the last call.
  static Future<Map<String, int>> takeUsage() async {
    try {
      final raw = await _ch.invokeMethod<String>('takeUsage');
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).cast<String, int>();
    } catch (_) {
      return {};
    }
  }

  /// A PNG as a small base64 JPEG, or null.
  static Future<String?> shrinkImage(Uint8List png) async {
    try {
      return await _ch.invokeMethod<String>('shrinkImage', png);
    } catch (_) {
      return null;
    }
  }

  /// A picked picture as a small base64 JPEG, or null.
  static Future<String?> pickImage() async {
    try {
      return await _ch.invokeMethod<String>('pickImage');
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, String>> googleSignIn(String clientId) async {
    try {
      return await _ch.invokeMapMethod<String, String>(
              'googleSignIn', clientId) ??
          {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> googleSignOut() async {
    try {
      await _ch.invokeMethod('googleSignOut');
    } catch (_) {}
  }
}
