import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// A notification that stays on the phone after the adhan, so someone who
/// wakes up late can see that it rang and when ("أذّن الفجر الساعة 05:12").
///
/// It is scheduled next to each adhan alarm, a few minutes after the prayer
/// time, so it shows up when the adhan has finished. It is separate from the
/// alarm's own notification, which disappears as soon as the adhan ends.
class ReceiptService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _channelId = 'adhan_receipt';

  /// How long after the prayer time the receipt appears (the adhan lasts
  /// about three minutes).
  static const Duration delay = Duration(minutes: 4);

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_adhan'),
        ),
      );
      _ready = true;
    } catch (_) {
      // Receipts are a convenience: never block the adhan because of them.
    }
  }

  /// Removes receipts that have not appeared yet. Receipts already showing
  /// are left alone, because that is the point of them.
  static Future<void> clearPending() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (_) {}
  }

  /// [at] is a moment in the phone's own clock.
  static Future<void> schedule({
    required int id,
    required DateTime at,
    required String prayerName,
    required String time,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.zonedSchedule(
        id: id,
        // Only the instant matters, so UTC is enough.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        title: 'أذّن $prayerName الساعة $time',
        body: 'لو الأذان فاتك، ده تأكيد إنه جه معاده.',
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            'تأكيد الأذان',
            channelDescription: 'إشعار بيفضل بعد الأذان عشان تعرف إنه اتأذن',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.status,
            visibility: NotificationVisibility.public,
            autoCancel: false,
          ),
        ),
      );
    } catch (_) {}
  }
}
