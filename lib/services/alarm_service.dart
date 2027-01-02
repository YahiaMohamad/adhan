import 'dart:convert';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';

import '../models/muadhin.dart';
import 'system_channel.dart';
import 'download_service.dart';
import 'next_prayer_sync.dart';
import 'prayer_calculator.dart';
import 'settings_service.dart';
import 'time_service.dart';

/// Schedules real Android alarms (the `alarm` package: foreground service,
/// alarm audio stream, full-screen intent, survives reboot). The Flutter side
/// only schedules; it never plays the adhan itself.
class AlarmService {
  /// How many days ahead are armed. Re-armed on every launch, so the window
  /// only runs out if the app is not opened for a whole month.
  static const int days = 30;
  static const int testId = 999;
  static const int _firstId = 1000;

  /// Set while an adhan is ringing, so rescheduling never cuts it off.
  static bool ringing = false;

  /// Bumped whenever voices or schedule change, so screens can reload.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static bool _busy = false;
  static bool _again = false;

  static Future<bool> hasAnyAdhanAudio() async {
    final m = await SettingsService.getMuadhin();
    return await DownloadService.downloadedPath(m.fileName) != null ||
        await DownloadService.downloadedPath(m.fajrFileName) != null;
  }

  static Future<void> scheduleDailyPrayers() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _schedule();
      } while (_again);
    } finally {
      _busy = false;
      SystemChannel.armBackup();
      NextPrayerSync.push();
      changes.value++;
    }
  }

  static Future<void> _schedule() async {
    if (ringing) return;

    // Never touch the schedule while an adhan is playing: replacing an alarm
    // silences it, which cut the adhan off a second after it started.
    final existing = await Alarm.getAlarms();
    if (await Alarm.isRinging()) {
      ringing = true;
      return;
    }
    final saved = {for (final a in existing) a.id: a};
    // Ids used to count days from "today", so every one of them moved each
    // midnight. Drop those first; the new ids belong to a calendar day.
    for (final a in existing) {
      if (a.id != testId && a.id < _firstId) await Alarm.stop(a.id);
    }
    final wanted = <int>{};
    final clockItems = <Map<String, Object>>[];

    await DownloadService.purgeInvalid();
    final Muadhin m = await SettingsService.getMuadhin();
    final normal = await DownloadService.downloadedPath(m.fileName);
    // The chosen Fajr sound; if it is not on the phone yet, the muadhin's own.
    final fajr = await SettingsService.getFajrSound();
    final fajrFile = await DownloadService.downloadedPath(fajr.fileName) ??
        await DownloadService.downloadedPath(m.fajrFileName);
    if (normal == null && fajrFile == null) return; // no audio: no silent alarms

    final enabled = await SettingsService.getAdhanEnabled();
    final now = TimeService.now();
    final offset = TimeService.offset;

    for (var day = 0; day < days; day++) {
      // Noon avoids any date slip around a daylight-saving change.
      final date = DateTime(now.year, now.month, now.day + day, 12);
      final t = PrayerCalculator.forDate(date);
      final times = [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha];

      for (var i = 0; i < 5; i++) {
        final name = PrayerCalculator.adhanNames[i];
        final prayerTime = times[i];
        if (!prayerTime.isAfter(now)) continue;
        if (enabled[name] == false) continue;

        // Fajr: its own recording, else the normal one. Others: normal.
        final audio = i == 0 ? (fajrFile ?? normal) : normal;
        if (audio == null) continue;

        final epochDay = DateTime.utc(date.year, date.month, date.day)
                .millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay;
        final id = _firstId + epochDay * 10 + i;
        wanted.add(id);
        // Real time → the phone's clock, which may be fast or slow.
        final ringAt = prayerTime.add(offset);

        if (day < 2) {
          clockItems.add({
            'key': '${ringAt.millisecondsSinceEpoch ~/ 60000}:$id',
            'hour': ringAt.hour,
            'minute': ringAt.minute,
            'label': 'أذان $name',
            'fajr': i == 0,
          });
        }

        final wantedSettings = _buildSettings(
          id: id,
          dateTime: ringAt,
          audioPath: audio,
          title: 'أذان $name دلوقتي',
          body: 'أذّن الساعة ${PrayerCalculator.format(prayerTime)}',
        );
        // Arming 150 alarms takes many seconds on a slow phone, so only what
        // changed is set again. Today and tomorrow are always re-armed, in
        // case the phone's cleaner dropped them.
        final old = saved[id];
        if (day >= 2 && old != null && _same(old, wantedSettings)) continue;
        await Alarm.set(alarmSettings: wantedSettings);
      }
    }

    // Only now drop what is no longer wanted (old days, disabled prayers).
    // Everything wanted was replaced in place, so there is never a moment
    // with no adhan scheduled.
    for (final a in existing) {
      if (a.id >= _firstId && !wanted.contains(a.id)) await Alarm.stop(a.id);
    }
  }

  /// Equal apart from a clock correction too small to matter.
  static bool _same(AlarmSettings a, AlarmSettings b) {
    if (a.dateTime.difference(b.dateTime).abs() > const Duration(seconds: 2)) {
      return false;
    }
    String rest(AlarmSettings x) =>
        jsonEncode(x.toJson()..remove('dateTime'));
    return rest(a) == rest(b);
  }

  /// Test adhan in [seconds]. False when no voice is downloaded.
  static Future<bool> scheduleTestAdhan({int seconds = 10}) async {
    final m = await SettingsService.getMuadhin();
    final audio = await DownloadService.downloadedPath(m.fileName) ??
        await DownloadService.downloadedPath(m.fajrFileName);
    if (audio == null) return false;
    await Alarm.set(
      alarmSettings: _buildSettings(
        id: testId,
        dateTime: DateTime.now().add(Duration(seconds: seconds)),
        audioPath: audio,
        title: 'تجربة الأذان',
        body: 'أذّن الساعة ${PrayerCalculator.format(DateTime.now().add(Duration(seconds: seconds)))}',
      ),
    );
    return true;
  }

  static AlarmSettings _buildSettings({
    required int id,
    required DateTime dateTime,
    required String audioPath,
    required String title,
    required String body,
  }) {
    return AlarmSettings(
      id: id,
      dateTime: dateTime,
      assetAudioPath: audioPath, // absolute path to the downloaded mp3
      loopAudio: false,
      vibrate: true,
      // No volume: the adhan plays on the ALARM stream (preferConnectedAudioDevice
      // is false, so Android's USAGE_ALARM) at whatever level the phone's alarm
      // volume has, and the app never changes that level.
      volumeSettings: const VolumeSettings.fixed(),
      preferConnectedAudioDevice: false,
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'إيقاف الأذان',
        icon: 'ic_stat_adhan',
        // After the adhan finishes on its own, a silent notification stays on
        // the phone ("أذّن الساعة 05:12"), so someone who wakes late knows it
        // really rang.
        keepNotificationAfterAlarmEnds: true,
      ),
      // Alarms live in Android's AlarmManager, so they survive the app being
      // closed; a "may not ring" warning would be wrong.
      warningNotificationOnKill: false,
      androidStopAlarmOnTermination: false,
      androidFullScreenIntent: true,
    );
  }
}
