import 'dart:convert';

import 'prayer_calculator.dart';
import 'system_channel.dart';
import 'time_service.dart';

/// Hands the coming days' prayer times to the phone side, which shows them in
/// the always-visible notification and the home-screen widget.
class NextPrayerSync {
  static Future<void> push() async {
    try {
      final now = TimeService.now();
      final offset = TimeService.offset;
      final list = <Map<String, Object>>[];
      for (var day = 0; day < 3; day++) {
        final date = DateTime(now.year, now.month, now.day + day, 12);
        final times = PrayerCalculator.six(PrayerCalculator.forDate(date));
        for (var i = 0; i < 6; i++) {
          final at = times[i].add(offset);
          if (at.isAfter(DateTime.now().subtract(const Duration(hours: 1)))) {
            list.add({
              'n': PrayerCalculator.names[i],
              't': at.millisecondsSinceEpoch,
              // The official time, even when the phone's clock is a bit off.
              's': times[i].millisecondsSinceEpoch,
            });
          }
        }
      }
      await SystemChannel.setSchedule(json.encode(list));
    } catch (_) {}
  }
}
