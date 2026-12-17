import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/prayer_calculator.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../widgets/update_widgets.dart';
import 'stay_alive_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenSettings});
  final VoidCallback onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late PrayerTimesData _data = PrayerCalculator.today();
  Map<String, bool> _enabled = const {};
  bool _hasAudio = true;
  bool _alarmSilent = false;
  bool _stayDone = true;
  bool _listenerOn = true;
  Timer? _timer;

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _data = PrayerCalculator.today());
    });
    AlarmService.changes.addListener(_reload);
    stayAliveDone().then((d) {
      if (mounted) setState(() => _stayDone = d);
    });
    SystemChannel.listenerEnabled().then((l) {
      if (mounted) setState(() => _listenerOn = l);
    });
    _reload();
  }

  Future<void> _reload() async {
    final enabled = await SettingsService.getAdhanEnabled();
    final hasAudio = await AlarmService.hasAnyAdhanAudio();
    final volume = await SystemChannel.alarmVolume();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _hasAudio = hasAudio;
      _alarmSilent = volume != null && volume <= 0;
    });
  }

  // The alarm volume can be changed outside the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
      SystemChannel.listenerEnabled().then((l) {
        if (mounted) setState(() => _listenerOn = l);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    AlarmService.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _toggle(String name) async {
    final on = !(_enabled[name] ?? true);
    setState(() => _enabled = {..._enabled, name: on});
    await SettingsService.setAdhanEnabled(name, on);
    await AlarmService.scheduleDailyPrayers();
  }

  String _minutes(int m) {
    if (m == 1) return 'دقيقة';
    if (m == 2) return 'دقيقتين';
    if (m <= 10) return '$m دقايق';
    return '$m دقيقة';
  }

  /// One line about the phone's clock, or null when there is nothing to say.
  String? _clockNote() {
    if (!TimeService.everSynced) {
      return 'لسه مظبطناش الساعة من النت، فالمواقيت ماشية على ساعة الموبايل.';
    }
    final secs = TimeService.offset.inSeconds;
    if (secs.abs() < 30) return null;
    final dir = secs > 0 ? 'مقدّمة' : 'متأخرة';
    final amount = secs.abs() < 60
        ? '${secs.abs()} ثانية'
        : _minutes((secs.abs() / 60).round());
    return 'ساعة موبايلك $dir $amount، والتطبيق واخد باله وهيأذن في المعاد الصح.';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final note = _clockNote();

    return ListView(
      padding: EdgeInsets.fromLTRB(
          20, 14, 20, 28 + 80 + MediaQuery.viewPaddingOf(context).bottom),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('أذان',
                      style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('مواقيت اليوم · القاهرة',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            Icon(Icons.mosque_rounded, color: scheme.primary, size: 28),
          ],
        ),
        const SizedBox(height: 18),
        _hero(scheme, text),
        const SizedBox(height: 22),
        const UpdateBanner(),
        if (!_listenerOn || !_stayDone) ...[
          Card(
            color: scheme.tertiaryContainer,
            child: ListTile(
              leading: const Icon(Icons.shield_moon_rounded),
              title: Text(_listenerOn ? 'جهّز الأذان عشان ميتقفلش' : 'فعّل الوصول للإشعارات'),
              subtitle: Text(_listenerOn ? 'خطوات بضغطة لكل واحدة.' : 'خطوة واحدة بتخلي الأذان في وقته من غير ما تضيّع البطارية.'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () async {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StayAliveScreen()));
                final d = await stayAliveDone();
                final l = await SystemChannel.listenerEnabled();
                if (mounted) setState(() {
                  _stayDone = d;
                  _listenerOn = l;
                });
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_alarmSilent) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Icon(Icons.volume_off_rounded, color: scheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'صوت المنبه على الصفر، يعني الأذان هيشتغل من غير ما تسمعه. ارفعه من هنا.',
                    style: text.bodySmall
                        ?.copyWith(color: scheme.onErrorContainer, height: 1.5),
                  ),
                ),
                TextButton(
                  onPressed: SystemChannel.openSoundSettings,
                  child: const Text('اضبطه'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (!_hasAudio) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Icon(Icons.download_rounded, color: scheme.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'لسه مفيش صوت أذان محمّل. اختار المؤذن مرة واحدة، وبعدها الأذان يشتغل عادي.',
                    style: text.bodySmall
                        ?.copyWith(color: scheme.onTertiaryContainer, height: 1.5),
                  ),
                ),
                TextButton(onPressed: widget.onOpenSettings, child: const Text('اختار')),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        Text('مواقيت اليوم',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < _data.rows.length; i++) ...[
                  if (i > 0) const Divider(indent: 18, endIndent: 18),
                  _row(i, scheme, text),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (note != null) ...[
          Text(note,
              textAlign: TextAlign.center,
              style: text.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
          const SizedBox(height: 6),
        ],
        Text(
          'المواقيت بتتحسب على الجهاز بالنظام المصري، من غير إنترنت.',
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _hero(ColorScheme scheme, TextTheme text) {
    final on = scheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.access_time_rounded, size: 18, color: on),
            const SizedBox(width: 8),
            Text('الصلاة القادمة',
                style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, color: on)),
          ]),
          const SizedBox(height: 14),
          Text(_data.nextName,
              style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: on)),
          const SizedBox(height: 8),
          Row(children: [
            Text(_data.nextTime,
                style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: on, fontFeatures: _tabular)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: on.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(PrayerCalculator.countdown(_data.remaining),
                  style: text.labelLarge?.copyWith(color: on, fontFeatures: _tabular)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _row(int i, ColorScheme scheme, TextTheme text) {
    final entry = _data.rows[i];
    final isNext = i == _data.nextIndex;
    final hasAdhan = PrayerCalculator.adhanNames.contains(entry.key);
    final on = _enabled[entry.key] ?? true;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.key,
                    style: text.titleMedium?.copyWith(
                      fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
                      color: isNext ? scheme.primary : scheme.onSurface,
                    )),
                if (isNext)
                  Text('القادمة',
                      style: text.labelSmall?.copyWith(color: scheme.primary)),
              ],
            ),
          ),
          Text(entry.value,
              style: text.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular)),
          const SizedBox(width: 6),
          if (hasAdhan)
            IconButton(
              tooltip: on ? 'الأذان مفعّل' : 'الأذان مقفول',
              onPressed: () => _toggle(entry.key),
              icon: Icon(
                on ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
                color: on ? scheme.primary : scheme.outline,
              ),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
