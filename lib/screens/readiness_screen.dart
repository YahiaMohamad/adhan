import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/permissions_service.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../widgets/app_bar_actions.dart';
import '../widgets/muadhin_sheet.dart';
import 'diag_screen.dart';

/// Everything the adhan needs from the phone, each checked for real by the
/// app (never ticked by the user), with a button that fixes it.
class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({super.key});

  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen>
    with WidgetsBindingObserver {
  PermissionSnapshot? _snap;
  bool _hasAudio = true;
  double? _volume;
  bool _keep = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final snap = await PermissionsService.snapshot();
    if (snap.dnd) await SystemChannel.allowAlarmsInDnd();
    final audio = await AlarmService.hasAnyAdhanAudio();
    final vol = await SystemChannel.alarmVolume();
    final keep = await SystemChannel.keepAliveOn();
    if (!mounted) return;
    setState(() {
      _snap = snap;
      _hasAudio = audio;
      _volume = vol;
      _keep = keep;
    });
  }

  Future<void> _ask(Future<bool> Function() request) async {
    await request();
    await _refresh();
  }

  Future<void> _pickVoice() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const MuadhinSheet(),
    );
    await AlarmService.scheduleDailyPrayers();
    _refresh();
  }

  bool _syncing = false;

  Future<void> _sync() async {
    setState(() => _syncing = true);
    final r = await TimeService.sync();
    if (r != null) await AlarmService.scheduleDailyPrayers();
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(r != null
              ? 'الساعة اتظبطت.'
              : 'محتاج نت عشان تتظبط. جرّب لما يكون فيه.')));
  }

  Future<void> _test() async {
    final ok = await AlarmService.scheduleTestAdhan(seconds: 10);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(ok
              ? 'الأذان التجريبي هيشتغل بعد ١٠ ثواني. اقفل الشاشة، أو اقفل التطبيق من الأحدث، وسيب الموبايل.'
              : 'اختار المؤذن الأول.')));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final s = _snap;
    final g = PermissionsService.gateway;
    final volOk = _volume == null || _volume! > 0;
    final checks = <bool>[
      _hasAudio,
      s?.notifications ?? false,
      s?.exactAlarms ?? false,
      s?.fullScreen ?? false,
      s?.battery ?? false,
      s?.dnd ?? false,
      volOk,
    ];
    final ready = s != null && checks.every((c) => c);

    return Scaffold(
      appBar: AppBar(
          title: const Text('جاهزية الأذان'),
          actions: const [FeedbackButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: ready ? scheme.primaryContainer : scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Icon(ready ? Icons.verified_rounded : Icons.info_outline_rounded,
                  color: ready
                      ? scheme.onPrimaryContainer
                      : scheme.onTertiaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ready
                      ? 'كل حاجة جاهزة. الأذان هيشتغل في وقته.'
                      : 'فيه حاجات لسه ناقصة. كل بند تحت بيتأكد منه التطبيق بنفسه.',
                  style: text.bodyMedium?.copyWith(
                      height: 1.5,
                      color: ready
                          ? scheme.onPrimaryContainer
                          : scheme.onTertiaryContainer),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          _Check(
            icon: Icons.record_voice_over_rounded,
            title: 'صوت الأذان',
            ok: _hasAudio,
            okText: 'المؤذن على موبايلك',
            body: 'اختار المؤذن ونزّل صوته.',
            button: 'اختار المؤذن',
            onPressed: _pickVoice,
          ),
          _Check(
            icon: Icons.volume_up_rounded,
            title: 'صوت المنبه',
            ok: volOk,
            okText: 'مسموع',
            body: 'صوت المنبه على الصفر، فالأذان هيشتغل من غير ما تسمعه.',
            button: 'ارفع الصوت',
            onPressed: () => SystemChannel.openSoundSettings(),
          ),
          _Check(
            icon: Icons.notifications_active_rounded,
            title: 'الإشعارات',
            ok: s?.notifications ?? false,
            okText: 'مسموحة',
            body: 'عشان يظهر الأذان على الشاشة وتقدر توقفه.',
            button: 'اسمح',
            onPressed: () => _ask(g.requestNotifications),
          ),
          _Check(
            icon: Icons.alarm_rounded,
            title: 'المنبهات الدقيقة',
            ok: s?.exactAlarms ?? false,
            okText: 'مسموحة',
            body: 'عشان الأذان يشتغل في ثانيته من غير تأخير.',
            button: 'اسمح',
            onPressed: () => _ask(g.requestExactAlarms),
          ),
          _Check(
            icon: Icons.phonelink_ring_rounded,
            title: 'تشغيل الشاشة وقت الأذان',
            ok: s?.fullScreen ?? false,
            okText: 'مسموح',
            body: 'عشان الشاشة تنوّر وتفتح على الأذان والموبايل مقفول.',
            button: 'اسمح',
            onPressed: () => _ask(g.requestFullScreen),
          ),
          _Check(
            icon: Icons.battery_saver_rounded,
            title: 'الشغل في الخلفية',
            ok: s?.battery ?? false,
            okText: 'من غير قيود',
            body: 'عشان النظام ميقفلش التطبيق وهو في جيبك.',
            button: 'اسمح',
            onPressed: () => _ask(g.requestBatteryUnrestricted),
          ),
          _Check(
            icon: Icons.do_not_disturb_on_rounded,
            title: 'وضع عدم الإزعاج',
            ok: s?.dnd ?? false,
            okText: 'الأذان بيعدّي',
            body: 'عشان الأذان يعدّي حتى لو عامل عدم إزعاج. فعّل ميقات في القايمة وارجع.',
            button: 'افتح الإعدادات',
            onPressed: () => _ask(g.requestDndAccess),
          ),
          const SizedBox(height: 6),
          Card(
            child: SwitchListTile(
              value: _keep,
              title: const Text('تشغيل الحماية'),
              subtitle: const Text(
                  'مقفولة من الأول. شغّلها لو الأذان اتأخر أو مارنّش. بيظهر معاها إشعار «ميقات شغّال» وبتستهلك بطارية أكتر بكتير.'),
              onChanged: (v) async {
                await SystemChannel.setKeepAlive(v);
                _refresh();
              },
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('لو موبايلك بيقفل التطبيقات لوحده',
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                      'بعض الموبايلات بتقفل أي تطبيق لما تمسح كل التطبيقات. افتح الإعدادات وفعّل «التشغيل التلقائي» أو «السماح بالخلفية» لميقات، ولو فيه قفل التطبيق في قايمة الأحدث استخدمه.',
                      style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant, height: 1.6)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                          onPressed: SystemChannel.openAutoStart,
                          child: const Text('التشغيل التلقائي')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                          onPressed: SystemChannel.openAppDetails,
                          child: const Text('معلومات التطبيق')),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: const Text('ظبط الساعة من النت'),
              subtitle: const Text('بيحصل لوحده. دوس لو عايز دلوقتي.'),
              trailing: _syncing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.sync_rounded),
              onTap: _syncing ? null : _sync,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: const Icon(Icons.play_circle_outline_rounded),
            label: const Text('جرّب الأذان بعد ١٠ ثواني'),
            onPressed: _test,
          ),
          const SizedBox(height: 6),
          Text(
              'أحسن اختبار: دوس الزرار، اقفل التطبيق من قايمة الأحدث، وسيب الموبايل. لو الأذان رنّ يبقى كل حاجة تمام.',
              textAlign: TextAlign.center,
              style: text.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.6)),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: const Text('تقرير الأذان'),
              subtitle: const Text('رنّ امتى، ولو فاتك إيه اللي منعه'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const DiagScreen())),
            ),
          ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.icon,
    required this.title,
    required this.ok,
    required this.okText,
    required this.body,
    required this.button,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final bool ok;
  final String okText;
  final String body;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(icon, color: ok ? scheme.primary : scheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(ok ? okText : body,
                    style: text.bodySmall?.copyWith(
                        color: ok ? scheme.primary : scheme.onSurfaceVariant,
                        height: 1.5)),
              ],
            ),
          ),
          if (ok)
            Icon(Icons.check_circle_rounded, color: scheme.primary)
          else
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(88, 44),
                  textStyle:
                      const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              onPressed: onPressed,
              child: Text(button),
            ),
        ],
      ),
    );
  }
}
