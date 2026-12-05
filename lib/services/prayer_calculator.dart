import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';

import 'time_service.dart';

class PrayerTimesData {
  /// Six rows, in order: Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha.
  final List<MapEntry<String, String>> rows;
  final int nextIndex; // index into [rows]; 0 when the next is tomorrow's Fajr
  final String nextName;
  final String nextTime;
  final Duration remaining;

  const PrayerTimesData({
    required this.rows,
    required this.nextIndex,
    required this.nextName,
    required this.nextTime,
    required this.remaining,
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

  static final DateFormat _fmt = DateFormat('HH:mm');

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

  static String format(DateTime t) => _fmt.format(t);

  static PrayerTimesData today() {
    final now = TimeService.now();
    final times = six(forDate(now));
    var idx = times.indexWhere((t) => t.isAfter(now));
    DateTime next;
    if (idx == -1) {
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 12);
      next = forDate(tomorrow).fajr;
      idx = 0;
    } else {
      next = times[idx];
    }
    var remaining = next.difference(now);
    if (remaining.isNegative) remaining = Duration.zero;

    return PrayerTimesData(
      rows: [
        for (var i = 0; i < 6; i++) MapEntry(names[i], format(times[i])),
      ],
      nextIndex: idx,
      nextName: names[idx],
      nextTime: format(next),
      remaining: remaining,
    );
  }

  static String countdown(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return '${two(h)}:${two(m)}:${two(s)}';
  }
}
