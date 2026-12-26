import 'package:adhan_app/services/format.dart';
import 'package:adhan_app/services/prayer_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('time left is written in Arabic', () {
    expect(untilText(Duration.zero), 'دلوقتي');
    expect(untilText(const Duration(hours: 2, minutes: 14)), 'بعد ساعتين و١٤ دقيقة');
  });

  test('clock is 12 hour', () {
    expect(clock12(DateTime(2026, 1, 1, 16, 7)), '٤:٠٧ م');
  });

  test('Cairo prayer times are in order', () {
    final t = PrayerCalculator.six(PrayerCalculator.forDate(DateTime(2026, 12, 1, 12)));
    for (var i = 1; i < t.length; i++) {
      expect(t[i].isAfter(t[i - 1]), isTrue);
    }
  });
}
