import 'dart:async';

import 'package:flutter/material.dart';

import '../models/muadhin.dart';
import '../services/account.dart';
import '../services/alarm_service.dart';
import '../services/download_service.dart';
import '../services/format.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../widgets/alarm_volume_bar.dart';
import '../widgets/muadhin_sheet.dart';
import '../widgets/update_widgets.dart';
import 'diag_screen.dart';
import 'feedback_screen.dart';
import 'publisher_screen.dart';
import 'readiness_screen.dart';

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
  bool _nextNotif = true;
  String? _email;

  @override
  void initState() {
    super.initState();
    SystemChannel.appVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
    SystemChannel.nextNotifOn().then((v) {
      if (mounted) setState(() => _nextNotif = v);
    });
    Account.email().then((v) {
      if (mounted) setState(() => _email = v);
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
      _snack('المعاينة مش راضية تشتغل. لازم المؤذن يكون متحمّل أو يكون فيه نت.');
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
        ? 'الأذان هيشتغل بعد ١٠ ثواني. اقفل الشاشة وجرّب.'
        : 'اختار المؤذن الأول.');
  }

  Future<void> _toggleAccount() async {
    if (_email != null) {
      await Account.signOut();
    } else {
      final error = await Account.signIn();
      if (error != null && mounted) _snack(error);
    }
    final email = await Account.email();
    if (mounted) setState(() => _email = email);
  }

  Future<void> _addWidget() async {
    final ok = await SystemChannel.pinWidget();
    if (!ok && mounted) {
      _snack('اضغط مطوّل على الشاشة الرئيسية، واختار «الويدجت»، وبعدها «ميقات».');
    }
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
    return 'آخر مرة: ${arDigits('${last.day}/${last.month}')}، ${clock12(last)}';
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
              subtitle: const Text('بعد ١٠ ثواني'),
              onTap: _test,
            ),
          ]),
        ),
        const SizedBox(height: 10),
        AlarmVolumeBar(active: _previewing != null),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('جاهزية الأذان'),
            subtitle: const Text('اتأكد إن الموبايل مش هيمنع الأذان، وجرّبه'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ReadinessScreen())),
          ),
        ),
        const SizedBox(height: 18),
        const _SectionLabel('على شاشة موبايلك'),
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: const Icon(Icons.timer_outlined),
              value: _nextNotif,
              title: const Text('إشعار الصلاة الجاية'),
              subtitle: const Text('إشعار هادي ثابت فيه المتبقي على الصلاة'),
              onChanged: (v) async {
                setState(() => _nextNotif = v);
                await SystemChannel.setNextNotif(v);
              },
            ),
            divider,
            ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('ضيف ويدجت ميقات'),
              subtitle: const Text('الصلاة الجاية ومواقيت اليوم جنب تطبيقاتك'),
              trailing: const Icon(Icons.add_rounded),
              onTap: _addWidget,
            ),
          ]),
        ),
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
        if (Account.enabled) ...[
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(_email == null ? 'ادخل بحساب جوجل' : 'اخرج من الحساب'),
              subtitle: Text(_email ?? 'اختياري، الأذان شغال من غيره'),
              onTap: _toggleAccount,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('عن الناشر'),
            subtitle: const Text('احنا مين، وتطبيقاتنا التانية'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PublisherScreen())),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.rate_review_outlined),
            title: const Text('ابعت رأيك أو مشكلة'),
            subtitle: const Text('بيوصلنا على طول'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const FeedbackScreen())),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.receipt_long_rounded),
            title: const Text('تقرير الأذان'),
            subtitle: const Text('رنّ امتى، ولو فاتك إيه اللي منعه'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const DiagScreen())),
          ),
        ),
        const SizedBox(height: 26),
        Text('ميقات · الإصدار ${arDigits(_version)}',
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
