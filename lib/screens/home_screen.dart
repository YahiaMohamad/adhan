import 'dart:async';

import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/format.dart';
import '../services/insider.dart';
import '../services/permissions_service.dart';
import '../services/prayer_calculator.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/home_footer.dart';
import '../widgets/app_bar_actions.dart';
import '../widgets/brand.dart';
import '../widgets/muadhin_sheet.dart';
import '../widgets/update_widgets.dart';
import 'readiness_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late PrayerTimesData _data = PrayerCalculator.today();
  Map<String, bool> _enabled = const {};
  bool _hasAudio = true;
  bool _alarmSilent = false;
  bool _permIssue = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Insider.screen('main');
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _data = PrayerCalculator.today());
    });
    AlarmService.changes.addListener(_reload);
    _reload();
  }

  Future<void> _reload() async {
    final enabled = await SettingsService.getAdhanEnabled();
    final hasAudio = await AlarmService.hasAnyAdhanAudio();
    final volume = await SystemChannel.alarmVolume();
    final snap = await PermissionsService.snapshot();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _hasAudio = hasAudio;
      _alarmSilent = volume != null && volume <= 0;
      _permIssue = !(snap.notifications &&
          snap.exactAlarms &&
          snap.fullScreen &&
          snap.battery);
      _data = PrayerCalculator.today();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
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

  Future<void> _pickVoice() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const MuadhinSheet(),
    );
    await AlarmService.scheduleDailyPrayers();
    _reload();
  }

  Future<void> _openReadiness() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ReadinessScreen()));
    _reload();
  }

  /// One short note about the phone's clock, or null when there is nothing to say.
  String? _clockNote() {
    if (!TimeService.everSynced) return null;
    final secs = TimeService.offset.inSeconds;
    if (secs.abs() < 60) return null;
    final dir = secs > 0 ? 'مقدّمة' : 'متأخرة';
    return 'ساعة موبايلك $dir ${untilText(Duration(seconds: secs.abs())).replaceFirst('بعد ', '')}. الأذان هيأذن في معاده الصح.';
  }

  /// The single most useful thing to tell the user right now, or nothing.
  Widget? _banner(ColorScheme scheme) {
    if (!_hasAudio) {
      return _Banner(
        icon: Icons.record_voice_over_rounded,
        title: 'اختار المؤذن',
        body: 'نزّل صوت الأذان عشان يأذن في معاده.',
        action: 'اختار',
        onTap: _pickVoice,
        color: scheme.tertiaryContainer,
        onColor: scheme.onTertiaryContainer,
      );
    }
    if (_alarmSilent) {
      return _Banner(
        icon: Icons.volume_off_rounded,
        title: 'صوت المنبه على الصفر',
        body: 'الأذان هيشتغل من غير ما تسمعه. ارفع صوت المنبه.',
        action: 'ارفعه',
        onTap: SystemChannel.openSoundSettings,
        color: scheme.errorContainer,
        onColor: scheme.onErrorContainer,
      );
    }
    if (_permIssue) {
      return _Banner(
        icon: Icons.notifications_off_rounded,
        title: 'الأذان محتاج إعداد',
        body: 'فيه إذن ناقص ممكن يخلّي الأذان يتأخر أو ميظهرش على الشاشة.',
        action: 'صلّحه',
        onTap: _openReadiness,
        color: scheme.errorContainer,
        onColor: scheme.onErrorContainer,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final note = _clockNote();

    return Scaffold(
      appBar: AppBar(
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const BrandMark(size: 36),
          const SizedBox(width: 10),
          Text(Brand.name, style: brandStyle(24, scheme.primary)),
        ]),
        actions: [
          const FeedbackButton(),
          SettingsButton(onReturn: _reload),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 4, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
        children: [
          _hero(scheme, text),
          const SizedBox(height: 14),
          ValueListenableBuilder<UpdateState>(
            valueListenable: UpdateService.state,
            builder: (context, s, _) {
              if (UpdateBanner.shows(s)) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: UpdateBanner(),
                );
              }
              final b = _banner(scheme);
              return b == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 14), child: b);
            },
          ),
          for (var i = 0; i < _data.rows.length; i++) _row(i, scheme, text),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(note,
                  textAlign: TextAlign.center,
                  style: text.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
            ),
          const HomeFooter(),
        ],
      ),
    );
  }

  Widget _hero(ColorScheme scheme, TextTheme text) {
    final d = _data;
    final span = d.nextAt.difference(d.prevAt).inSeconds;
    final done = TimeService.now().difference(d.prevAt).inSeconds;
    final progress = span <= 0 ? 0.0 : (done / span).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Brand.green, Brand.deep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('الصلاة الجاية',
                  style: text.labelLarge
                      ?.copyWith(color: Brand.cream.withValues(alpha: .75))),
            ),
            Text('القاهرة',
                style: text.labelMedium
                    ?.copyWith(color: Brand.cream.withValues(alpha: .7))),
          ]),
          const SizedBox(height: 2),
          // The time drops under the name on large system fonts.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(d.nextName,
                  style: const TextStyle(
                      fontFamily: 'Plex',
                      fontSize: 38,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.3)),
              Text(d.nextTime,
                  style: const TextStyle(
                      fontFamily: 'Plex',
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      color: Brand.gold)),
            ],
          ),
          const SizedBox(height: 4),
          Text(untilText(d.remaining),
              style: text.titleMedium?.copyWith(
                  color: Brand.cream, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          SunArc(progress: progress),
        ],
      ),
    );
  }

  /// Gold on the dark green of the light theme; on the pale green of the dark
  /// theme it would disappear.
  Color _nextAccent(ColorScheme scheme) =>
      scheme.brightness == Brightness.light ? Brand.gold : scheme.onPrimary;

  Widget _row(int i, ColorScheme scheme, TextTheme text) {
    final entry = _data.rows[i];
    final isNext = i == _data.nextIndex;
    final hasAdhan = PrayerCalculator.adhanNames.contains(entry.key);
    final on = _enabled[entry.key] ?? true;
    final fg = isNext ? scheme.onPrimary : scheme.onSurface;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
      decoration: BoxDecoration(
        color: isNext ? scheme.primary : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsetsDirectional.only(end: 12),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isNext ? _nextAccent(scheme) : scheme.outlineVariant,
            ),
          ),
          Expanded(
            child: Text(entry.key,
                style: text.titleMedium?.copyWith(
                  fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
                  color: hasAdhan ? fg : scheme.onSurfaceVariant,
                )),
          ),
          Text(entry.value,
              style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: hasAdhan ? fg : scheme.onSurfaceVariant)),
          if (hasAdhan)
            IconButton(
              tooltip: on ? 'الأذان شغال' : 'الأذان مقفول',
              onPressed: () => _toggle(entry.key),
              icon: Icon(
                on ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
                color: isNext
                    ? (on
                        ? _nextAccent(scheme)
                        : scheme.onPrimary.withValues(alpha: .55))
                    : (on ? scheme.primary : scheme.outline),
              ),
            )
          else
            const SizedBox(width: 48, height: 52),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
    required this.color,
    required this.onColor,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onTap;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Icon(icon, color: onColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: text.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700, color: onColor)),
                const SizedBox(height: 2),
                Text(body,
                    style: text.bodySmall?.copyWith(color: onColor, height: 1.5)),
              ],
            ),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(foregroundColor: onColor),
            child: Text(action,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ],
      ),
    );
  }
}
