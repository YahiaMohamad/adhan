import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/muadhin.dart';
import '../services/alarm_service.dart';
import '../services/download_service.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../widgets/alarm_volume_bar.dart';
import '../widgets/muadhin_sheet.dart';
import '../widgets/schedule_info.dart';
import '../widgets/update_widgets.dart';
import 'permissions_screen.dart';
import 'diag_screen.dart';
import 'stay_alive_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Muadhin? _muadhin;
  bool _syncing = false;
  StreamSubscription<void>? _endedSub;

  /// 'normal' or 'fajr' while a preview is playing, else null.
  String? _previewing;
  String _version = '';

  @override
  void initState() {
    super.initState();
    SystemChannel.appVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
    AlarmService.changes.addListener(_reload);
    _endedSub = SystemChannel.onPreviewEnded.listen((_) {
      if (mounted) setState(() => _previewing = null);
    });
    _reload();
  }

  @override
  void dispose() {
    AlarmService.changes.removeListener(_reload);
    _endedSub?.cancel();
    SystemChannel.previewStop();
    super.dispose();
  }

  /// Plays the selected voice on the alarm stream, the same one the adhan uses.
  Future<void> _preview({required bool fajr}) async {
    final key = fajr ? 'fajr' : 'normal';
    if (_previewing == key) {
      await SystemChannel.previewStop();
      if (mounted) setState(() => _previewing = null);
      return;
    }
    final m = _muadhin ?? await SettingsService.getMuadhin();
    setState(() => _previewing = key);
    final local =
        await DownloadService.downloadedPath(fajr ? m.fajrFileName : m.fileName);
    final ok = await SystemChannel.previewStart(
        local ?? (fajr ? m.fajrDownloadUrl : m.downloadUrl));
    if (!mounted) return;
    if (!ok) {
      setState(() => _previewing = null);
      _snack('تعذر تشغيل المعاينة. لازم المؤذن يكون متحمّل أو يكون فيه نت.');
    }
  }

  Future<void> _reload() async {
    final m = await SettingsService.getMuadhin();
    if (mounted) setState(() => _muadhin = m);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openVoices() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const MuadhinSheet(),
    );
    await _reload();
    await AlarmService.scheduleDailyPrayers(); // re-arm with the new file
  }

  Future<void> _test() async {
    final ok = await AlarmService.scheduleTestAdhan(seconds: 10);
    if (!mounted) return;
    _snack(ok
        ? 'الأذان هيشتغل بعد 10 ثواني. اقفل الشاشة وجرّب.'
        : 'لازم تحمّل صوت المؤذن الأول من فوق.');
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    final r = await TimeService.sync();
    if (r != null) await AlarmService.scheduleDailyPrayers();
    if (!mounted) return;
    setState(() => _syncing = false);
    _snack(r != null
        ? 'اتظبطت الساعة من النت.'
        : 'مفيش نت دلوقتي، فالتطبيق ماشي على ساعة الموبايل.');
  }

  String _syncSubtitle() {
    final last = TimeService.lastSync;
    if (last == null) return 'لسه متظبطتش من النت';
    return 'آخر مرة: ${DateFormat('d/M  HH:mm').format(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    const divider = Divider(indent: 18, endIndent: 18);

    return ListView(
      padding: EdgeInsets.fromLTRB(
          20, 14, 20, 28 + 80 + MediaQuery.viewPaddingOf(context).bottom),
      children: [
        Text('الإعدادات',
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 18),
        const _SectionLabel('المظهر'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.light, label: Text('فاتح')),
                ButtonSegment(value: ThemeMode.dark, label: Text('داكن')),
                ButtonSegment(value: ThemeMode.system, label: Text('النظام')),
              ],
              selected: {widget.themeMode},
              onSelectionChanged: (s) => widget.onThemeModeChanged(s.first),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const _SectionLabel('الأذان'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.record_voice_over_rounded),
              title: const Text('المؤذن'),
              subtitle: Text(_muadhin?.nameArabic ?? ''),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _openVoices,
            ),
            divider,
            ListTile(
              leading: const Icon(Icons.volume_up_rounded),
              title: const Text('معاينة الأذان بصوت المنبه'),
              subtitle: const Text('اسمعه بنفس الصوت اللي هيشتغل بيه، وظبط الصوت وانت سامع'),
              trailing: Icon(_previewing == 'normal'
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline_rounded),
              onTap: () => _preview(fajr: false),
            ),
            divider,
            ListTile(
              leading: const Icon(Icons.nightlight_round),
              title: const Text('معاينة أذان الفجر'),
              subtitle: const Text('فيه «الصلاة خير من النوم»'),
              trailing: Icon(_previewing == 'fajr'
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline_rounded),
              onTap: () => _preview(fajr: true),
            ),
            divider,
            ListTile(
              leading: const Icon(Icons.play_circle_outline_rounded),
              title: const Text('جرّب الأذان'),
              subtitle: const Text('بعد 10 ثواني'),
              onTap: _test,
            ),
          ]),
        ),
        const SizedBox(height: 10),
        AlarmVolumeBar(active: _previewing != null),
        const SizedBox(height: 10),
        const Card(child: ScheduleInfo()),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.shield_moon_rounded),
            title: const Text('خلّي الأذان ميتقفلش'),
            subtitle: const Text('بطارية وتشغيل تلقائي وقفل التطبيق، بضغطة لكل واحد'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const StayAliveScreen())),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.receipt_long_rounded),
            title: const Text('سجل الأذان'),
            subtitle: const Text('بيوضح التطبيق اتقفل ليه وامتى الأذان رن'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DiagScreen())),
          ),
        ),
        const SizedBox(height: 18),
        const _SectionLabel('الساعة'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.public_rounded),
            title: const Text('ظبط الساعة من النت'),
            subtitle: Text(_syncSubtitle()),
            trailing: _syncing
                ? const SizedBox(
                    width: 22, height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Icon(Icons.sync_rounded),
            onTap: _syncing ? null : _sync,
          ),
        ),
        const SizedBox(height: 18),
        const _SectionLabel('التطبيق'),
        Card(child: UpdateTile(currentVersion: _version)),
        const SizedBox(height: 18),
        const _SectionLabel('الأذونات'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('أذونات الأذان'),
            subtitle: const Text('الإشعارات، المنبهات، الخلفية، عدم الإزعاج، الشاشة'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (route) => PermissionsScreen(
                firstRun: false,
                onFinished: (_) {
                  Navigator.pop(route);
                  AlarmService.scheduleDailyPrayers();
                },
              ),
            )),
          ),
        ),
        const SizedBox(height: 26),
        Text('أذان · الإصدار $_version',
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Text(label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
    );
  }
}
