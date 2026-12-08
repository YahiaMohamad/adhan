import 'dart:async';

import 'package:flutter/services.dart';

/// Small native bridge (see MainActivity.kt). Every call fails soft.
class SystemChannel {
  static const _ch = MethodChannel('adhan/system');

  static final StreamController<void> _previewEnded =
      StreamController<void>.broadcast();
  static bool _wired = false;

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
}
