/// Arabic-Indic digits, 12-hour clock and friendly durations.
String arDigits(Object? v) => '$v'.replaceAllMapped(
    RegExp(r'[0-9]'), (m) => String.fromCharCode(0x0660 + int.parse(m[0]!)));

/// 5:15 ص / 4:57 م, in Arabic digits.
String clock12(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '${arDigits('$h:$m')} ${t.hour < 12 ? 'ص' : 'م'}';
}

String _hours(int h) {
  if (h == 1) return 'ساعة';
  if (h == 2) return 'ساعتين';
  if (h <= 10) return '${arDigits(h)} ساعات';
  return '${arDigits(h)} ساعة';
}

String _minutes(int m) {
  if (m == 1) return 'دقيقة';
  if (m == 2) return 'دقيقتين';
  if (m <= 10) return '${arDigits(m)} دقايق';
  return '${arDigits(m)} دقيقة';
}

/// "بعد ساعتين و١٤ دقيقة".
String untilText(Duration d) {
  final total = d.inMinutes + (d.inSeconds.remainder(60) > 0 ? 1 : 0);
  if (total <= 0) return 'دلوقتي';
  final h = total ~/ 60;
  final m = total % 60;
  if (h == 0) return 'بعد ${_minutes(m)}';
  if (m == 0) return 'بعد ${_hours(h)}';
  return 'بعد ${_hours(h)} و${_minutes(m)}';
}
