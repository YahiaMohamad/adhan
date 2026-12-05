import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/muadhin.dart';
import '../services/alarm_service.dart';
import '../services/settings_service.dart';
import '../services/time_service.dart';
import '../widgets/muadhin_sheet.dart';
import 'permissions_screen.dart';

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

  @override
  void initState() {
    super.initState();
    AlarmService.changes.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    AlarmService.changes.removeListener(_reload);
    super.dispose();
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
              leading: const Icon(Icons.play_circle_outline_rounded),
              title: const Text('جرّب الأذان'),
              subtitle: const Text('بعد 10 ثواني'),
              onTap: _test,
            ),
          ]),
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
        const _SectionLabel('الأذونات'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('أذونات الأذان'),
            subtitle: const Text('الإشعارات، المنبهات، الخلفية، عدم الإزعاج'),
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
        Text('أذان · الإصدار 1.0.0',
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
