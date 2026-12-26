import 'package:adhan/adhan.dart';

import 'format.dart';
import 'time_service.dart';

class PrayerTimesData {
  /// Six rows, in order: Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha.
  final List<MapEntry<String, String>> rows;
  final int nextIndex; // index into [rows]; 0 when the next is tomorrow's Fajr
  final String nextName;
  final String nextTime;
  final Duration remaining;
  final DateTime nextAt;
  final DateTime prevAt;

  const PrayerTimesData({
    required this.rows,
    required this.nextIndex,
    required this.nextName,
    required this.nextTime,
    required this.remaining,
    required this.nextAt,
    required this.prevAt,
  });
}

/// Prayer times for Cairo, Egyptian General Authority of Survey method,
/// computed on the device. No network.
class PrayerCalculator {
  static const double latitude = 30.0444;
  static const double longitude = 31.2357;

  static const List<String> names = [
    'الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء',
  ];

  /// The five that ring. Sunrise is shown but never rings.
  static const List<String> adhanNames = [
    'الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء',
  ];

  static PrayerTimes forDate(DateTime date) {
    final params = CalculationMethod.egyptian.getParameters();
    params.madhab = Madhab.shafi;
    return PrayerTimes(
      Coordinates(latitude, longitude),
      DateComponents.from(date),
      params,
    );
  }

  static List<DateTime> six(PrayerTimes t) =>
      [t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha];

  static String format(DateTime t) => clock12(t);

  static PrayerTimesData today() {
    final now = TimeService.now();
    final times = six(forDate(now));
    var idx = times.indexWhere((t) => t.isAfter(now));
    DateTime next;
    var afterIsha = false;
    if (idx == -1) {
      afterIsha = true;
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 12);
      next = forDate(tomorrow).fajr;
      idx = 0;
    } else {
      next = times[idx];
    }
    DateTime prev;
    if (afterIsha) {
      prev = times[5];
    } else if (idx > 0) {
      prev = times[idx - 1];
    } else {
      final y = DateTime(now.year, now.month, now.day - 1, 12);
      prev = forDate(y).isha;
    }
    var remaining = next.difference(now);
    if (remaining.isNegative) remaining = Duration.zero;

    return PrayerTimesData(
      rows: [
        // After isha the highlighted fajr is tomorrow's: show the same time
        // as the header.
        for (var i = 0; i < 6; i++)
          MapEntry(names[i], format(i == idx ? next : times[i])),
      ],
      nextIndex: idx,
      nextName: names[idx],
      nextTime: format(next),
      remaining: remaining,
      nextAt: next,
      prevAt: prev,
    );
  }
}
