import 'dart:async';

import 'package:flutter/material.dart';

import '../models/muadhin.dart';
import '../services/account.dart';
import '../services/alarm_service.dart';
import '../services/download_service.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../theme/app_theme.dart';
import '../widgets/alarm_volume_bar.dart';
import '../widgets/app_bar_actions.dart';
import '../widgets/muadhin_sheet.dart';
import '../services/update_service.dart';
import '../widgets/update_widgets.dart';
import 'diag_screen.dart';
import 'help_screen.dart';
import 'publisher_screen.dart';
import 'readiness_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Muadhin? _muadhin;
  FajrSound? _fajr;
  int _sunrise = 0;
  StreamSubscription<void>? _endedSub;

  /// 'normal' or 'fajr' while a preview is playing, else null.
  String? _previewing;
  String _version = '';
  bool _nextNotif = false;
  String? _email;

  @override
  void initState() {
    super.initState();
    SystemChannel.appVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
    SystemChannel.sunriseMode().then((v) {
      if (mounted) setState(() => _sunrise = v);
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
    final f = fajr
        ? _fajr ?? await SettingsService.getFajrSound()
        : FajrSound(m, withPhrase: false);
    setState(() => _previewing = key);
    final local = await DownloadService.downloadedPath(f.fileName);
    final ok = await SystemChannel.previewStart(local ?? f.url);
    if (!mounted) return;
    if (!ok) {
      setState(() => _previewing = null);
      _snack('محتاج نت عشان تسمعه. جرّب لما يكون فيه.');
    }
  }

  Future<void> _reload() async {
    final m = await SettingsService.getMuadhin();
    final f = await SettingsService.getFajrSound();
    if (mounted) {
      setState(() {
        _muadhin = m;
        _fajr = f;
      });
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openVoices({bool fajr = false}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MuadhinSheet(fajr: fajr),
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

  void _open(Widget page) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    const divider = Divider(indent: 18, endIndent: 18);

    final vertical = MediaQuery.textScalerOf(context).scale(14) > 18;

    return Scaffold(
      appBar: AppBar(
          title: const Text('الإعدادات'), actions: const [FeedbackButton()]),
      body: ListView(
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
      children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: _TopCard(
                icon: Icons.chat_bubble_outline,
                label: 'ابعت رأيك',
                onTap: () => openFeedback(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TopCard(
                icon: Icons.apps_rounded,
                label: 'تطبيقاتنا',
                onTap: () => _open(const PublisherScreen()),
              ),
            ),
          ]),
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
              leading: const Icon(Icons.wb_twilight_rounded),
              title: const Text('أذان الفجر'),
              subtitle: Text(_fajr?.label ?? ''),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openVoices(fajr: true),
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
              subtitle: Text((_fajr?.withPhrase ?? true)
                  ? 'فيه «الصلاة خير من النوم»'
                  : 'من غير «الصلاة خير من النوم»'),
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
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تنبيه الشروق',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  direction: vertical ? Axis.vertical : Axis.horizontal,
                  style: vertical
                      ? SegmentedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)))
                      : null,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('مقفول')),
                    ButtonSegment(value: 1, label: Text('صامت')),
                    ButtonSegment(value: 2, label: Text('عصافير')),
                  ],
                  selected: {_sunrise},
                  onSelectionChanged: (v) async {
                    setState(() => _sunrise = v.first);
                    await SystemChannel.setSunriseMode(v.first);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Column(children: [
            _PageTile(
              icon: Icons.verified_user_outlined,
              title: 'جاهزية الأذان',
              subtitle: 'اتأكد إن الموبايل مش هيمنع الأذان، وجرّبه',
              onTap: () => _open(const ReadinessScreen()),
            ),
            divider,
            _PageTile(
              icon: Icons.receipt_long_rounded,
              title: 'تقرير الأذان',
              subtitle: 'رنّ امتى، ولو فاتك إيه اللي منعه',
              onTap: () => _open(const DiagScreen()),
            ),
          ]),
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
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: AppTheme.mode,
              builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                direction: vertical ? Axis.vertical : Axis.horizontal,
                // Stacked on large fonts; the pill shape would cut the text.
                style: vertical
                    ? SegmentedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)))
                    : null,
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system, label: Text('زي الموبايل')),
                  ButtonSegment(value: ThemeMode.light, label: Text('فاتح')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('غامق')),
                ],
                selected: {mode},
                onSelectionChanged: (s) {
                  AppTheme.mode.value = s.first;
                  SettingsService.setThemeMode(s.first);
                },
              ),
            ),
          ),
        ),
        if (Account.enabled) ...[
          const SizedBox(height: 18),
          const _SectionLabel('الحساب'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(_email ?? 'ادخل بحساب جوجل'),
              subtitle: Text(_email == null
                  ? 'عشان نوصلك لو اشتكيت أو طلبت حاجة'
                  : 'اخرج من الحساب'),
              onTap: _toggleAccount,
            ),
          ),
        ],
        const SizedBox(height: 18),
        const _SectionLabel('التطبيق'),
        Card(
          child: Column(children: [
            UpdateTile(currentVersion: _version),
            divider,
            const _BetaSwitch(),
            divider,
            _PageTile(
              icon: Icons.help_outline_rounded,
              title: 'اشرح لي التطبيق',
              onTap: () => _open(const HelpScreen()),
            ),
            divider,
            _PageTile(
              icon: Icons.info_outline_rounded,
              title: 'عن الناشر',
              onTap: () => _open(const PublisherScreen(title: 'عن الناشر')),
            ),
          ]),
        ),
      ],
      ),
    );
  }
}

/// One of the two cards that are always first.
class _TopCard extends StatelessWidget {
  const _TopCard(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

/// A row that opens a page: the arrow points forward (left in Arabic).
class _PageTile extends StatelessWidget {
  const _PageTile(
      {required this.icon,
      required this.title,
      required this.onTap,
      this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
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

/// «النسخ التجريبية»: off from the start.
class _BetaSwitch extends StatefulWidget {
  const _BetaSwitch();

  @override
  State<_BetaSwitch> createState() => _BetaSwitchState();
}

class _BetaSwitchState extends State<_BetaSwitch> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    UpdateService.beta().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<void> _set(bool on) async {
    setState(() => _on = on);
    await UpdateService.setBeta(on);
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        secondary: const Icon(Icons.science_outlined),
        title: const Text('النسخ التجريبية'),
        subtitle: const Text('توصلك الجديدة قبل الناس، وممكن يبقى فيها غلط.'),
        value: _on,
        onChanged: _set,
      );
}
