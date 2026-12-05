import 'package:flutter/services.dart';

/// Small native bridge (see MainActivity.kt). Every call fails soft.
class SystemChannel {
  static const _ch = MethodChannel('adhan/system');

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
}
