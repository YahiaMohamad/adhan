import 'package:permission_handler/permission_handler.dart';

import 'system_channel.dart';

/// What the app needs from Android, in the four groups the UI shows.
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.notifications,
    required this.exactAlarms,
    required this.battery,
    required this.dnd,
    required this.fullScreen,
  });

  final bool notifications;
  final bool exactAlarms;
  final bool battery;
  final bool dnd;
  final bool fullScreen;

  bool get allGranted =>
      notifications && exactAlarms && battery && dnd && fullScreen;
}

/// Thin wrapper so screens can be tested without touching the platform.
abstract class PermissionGateway {
  Future<bool> notificationsGranted();
  Future<bool> requestNotifications();
  Future<bool> exactAlarmsGranted();
  Future<bool> requestExactAlarms();
  Future<bool> batteryUnrestricted();
  Future<bool> requestBatteryUnrestricted();
  Future<bool> dndAccessGranted();
  Future<bool> requestDndAccess();
  Future<bool> fullScreenGranted();
  Future<bool> requestFullScreen();
}

class DevicePermissionGateway implements PermissionGateway {
  const DevicePermissionGateway();

  @override
  Future<bool> notificationsGranted() =>
      _safe(() async => (await Permission.notification.status).isGranted);

  @override
  Future<bool> requestNotifications() =>
      _safe(() async => (await Permission.notification.request()).isGranted);

  @override
  Future<bool> exactAlarmsGranted() =>
      _safe(() async => (await Permission.scheduleExactAlarm.status).isGranted);

  @override
  Future<bool> requestExactAlarms() =>
      _safe(() async => (await Permission.scheduleExactAlarm.request()).isGranted);

  @override
  Future<bool> batteryUnrestricted() => _safe(
      () async => (await Permission.ignoreBatteryOptimizations.status).isGranted);

  @override
  Future<bool> requestBatteryUnrestricted() => _safe(() async =>
      (await Permission.ignoreBatteryOptimizations.request()).isGranted);

  @override
  Future<bool> dndAccessGranted() => _safe(
      () async => (await Permission.accessNotificationPolicy.status).isGranted);

  @override
  Future<bool> requestDndAccess() => _safe(() async =>
      (await Permission.accessNotificationPolicy.request()).isGranted);

  @override
  Future<bool> fullScreenGranted() => SystemChannel.fullScreenIntentGranted();

  @override
  Future<bool> requestFullScreen() async {
    await SystemChannel.openFullScreenIntentSettings();
    return SystemChannel.fullScreenIntentGranted();
  }

  /// A platform that does not answer counts as "not granted" instead of
  /// crashing the first-run screen.
  Future<bool> _safe(Future<bool> Function() call) async {
    try {
      return await call();
    } catch (_) {
      return false;
    }
  }
}

class PermissionsService {
  /// Swapped in tests.
  static PermissionGateway gateway = const DevicePermissionGateway();

  static Future<PermissionSnapshot> snapshot() async => PermissionSnapshot(
        notifications: await gateway.notificationsGranted(),
        exactAlarms: await gateway.exactAlarmsGranted(),
        battery: await gateway.batteryUnrestricted(),
        dnd: await gateway.dndAccessGranted(),
        fullScreen: await gateway.fullScreenGranted(),
      );
}
