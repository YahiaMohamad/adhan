import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/muadhin.dart';
import '../services/alarm_service.dart';
import '../services/download_service.dart';
import '../services/settings_service.dart';

/// Shows what is really armed on the phone: how many adhans are scheduled,
/// the next one, and whether the Fajr recording is in place.
class ScheduleInfo extends StatefulWidget {
  const ScheduleInfo({super.key});

  @override
  State<ScheduleInfo> createState() => _ScheduleInfoState();
}

class _ScheduleInfoState extends State<ScheduleInfo> {
  String _title = '...';
  String _detail = '';
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    AlarmService.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    AlarmService.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final alarms = (await Alarm.getAlarms()).where((a) => a.id != AlarmService.testId).toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final Muadhin m = await SettingsService.getMuadhin();
    final fajrOk = await DownloadService.downloadedPath(m.fajrFileName) != null;
    if (!mounted) return;
    setState(() {
      _bad = alarms.isEmpty;
      if (alarms.isEmpty) {
        _title = 'مفيش أذان متظبط!';
        _detail = 'افتح التطبيق مرة، ولو فضل كده نزّل صوت المؤذن واختار أذونات الأذان.';
      } else {
        final next = alarms.first;
        final when = DateFormat('d/M HH:mm').format(next.dateTime);
        _title = '${alarms.length} أذان متظبط';
        _detail = 'الجاي: ${next.notificationSettings.title.replaceFirst('حان الآن موعد ', '')}'
            ' · $when\n${fajrOk ? 'أذان الفجر الخاص موجود' : 'أذان الفجر بيستخدم الأذان العادي (نزّل الصوت تاني)'}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(_bad ? Icons.error_outline_rounded : Icons.alarm_on_rounded,
          color: _bad ? scheme.error : null),
      title: Text(_title),
      subtitle: Text(_detail),
      trailing: IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () async {
            await AlarmService.scheduleDailyPrayers();
          }),
    );
  }
}
