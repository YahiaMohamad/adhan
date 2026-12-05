import 'package:adhan_app/services/prayer_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('countdown is HH:MM:SS, zero padded', () {
    expect(PrayerCalculator.countdown(Duration.zero), '00:00:00');
    expect(
      PrayerCalculator.countdown(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '01:02:03',
    );
  });

  test('Cairo prayer times are in order', () {
    final t = PrayerCalculator.six(PrayerCalculator.forDate(DateTime(2026, 12, 1, 12)));
    for (var i = 1; i < t.length; i++) {
      expect(t[i].isAfter(t[i - 1]), isTrue);
    }
  });
}
