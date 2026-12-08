import 'package:flutter/material.dart';

import '../services/permissions_service.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';

/// Four Android permissions explained in plain Egyptian Arabic. Every button
/// opens the right Android screen by itself.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, required this.firstRun, required this.onFinished});

  final bool firstRun;

  /// true = finished (arm the alarms), false = skipped.
  final ValueChanged<bool> onFinished;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen>
    with WidgetsBindingObserver {
  PermissionSnapshot? _snap;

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

  // Settings-backed permissions only show their real state after coming back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await PermissionsService.snapshot();
    if (s.dnd) await SystemChannel.allowAlarmsInDnd();
    if (mounted) setState(() => _snap = s);
  }

  Future<void> _ask(Future<bool> Function() request) async {
    await request();
    await _refresh();
  }

  Future<void> _finish() async {
    await SettingsService.setPermissionsChecked(true);
    await SystemChannel.allowAlarmsInDnd();
    widget.onFinished(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final s = _snap;
    final g = PermissionsService.gateway;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                      bottom: 16 + MediaQuery.viewPaddingOf(context).bottom),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                            color: scheme.primaryContainer, shape: BoxShape.circle),
                        child: Icon(Icons.notifications_active_rounded,
                            size: 30, color: scheme.onPrimaryContainer),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text('محتاجين ٥ أذونات بس',
                        style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'عشان الأذان يشتغل في معاده في أي ظرف، والشاشة مقفولة، والموبايل صامت، أو حتى وانت عامل عدم إزعاج، لازم تسمح بخمس حاجات من إعدادات الموبايل. كل زرار هنا هيوديك على الشاشة الصح على طول.',
                      style: text.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant, height: 1.6),
                    ),
                    const SizedBox(height: 22),
                    _PermissionCard(
                      icon: Icons.notifications_active_rounded,
                      title: 'الإشعارات',
                      body: 'عشان يظهر الأذان على الشاشة وتقدر توقفه من برّه.',
                      button: 'السماح',
                      granted: s?.notifications ?? false,
                      onPressed: () => _ask(g.requestNotifications),
                    ),
                    _PermissionCard(
                      icon: Icons.alarm_rounded,
                      title: 'المنبهات الدقيقة',
                      body: 'عشان الأذان ينطلق في معاده بالثانية من غير تأخير.',
                      button: 'السماح',
                      granted: s?.exactAlarms ?? false,
                      onPressed: () => _ask(g.requestExactAlarms),
                    ),
                    _PermissionCard(
                      icon: Icons.battery_saver_rounded,
                      title: 'الشغل في الخلفية',
                      body: 'عشان النظام ميقفلش التطبيق وينسى الأذان وهو في جيبك.',
                      button: 'فتح الإعدادات',
                      granted: s?.battery ?? false,
                      onPressed: () => _ask(g.requestBatteryUnrestricted),
                    ),
                    _PermissionCard(
                      icon: Icons.do_not_disturb_on_rounded,
                      title: 'وضع عدم الإزعاج',
                      body: 'عشان الأذان يعدّي حتى لو عامل عدم إزعاج. هتلاقي اسم التطبيق في القايمة، فعّله وارجع.',
                      button: 'فتح الإعدادات',
                      granted: s?.dnd ?? false,
                      onPressed: () => _ask(g.requestDndAccess),
                    ),
                    _PermissionCard(
                      icon: Icons.phonelink_ring_rounded,
                      title: 'تشغيل الشاشة وقت الأذان',
                      body: 'عشان الشاشة تنوّر وتفتح على الأذان لما الموبايل مقفول.',
                      button: 'فتح الإعدادات',
                      granted: s?.fullScreen ?? false,
                      onPressed: () => _ask(g.requestFullScreen),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _finish,
                child: Text((s?.allGranted ?? false) ? 'تمام، يلا نبدأ' : 'متابعة'),
              ),
              if (widget.firstRun)
                TextButton(
                  onPressed: () => widget.onFinished(false),
                  child: const Text('مش دلوقتي'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.button,
    required this.granted,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String body;
  final String button;
  final bool granted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: granted ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: granted ? scheme.onSecondaryContainer : scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: granted ? scheme.onSecondaryContainer : scheme.onSurface,
                  )),
            ),
            if (granted) Icon(Icons.check_circle_rounded, color: scheme.primary),
          ]),
          const SizedBox(height: 6),
          Text(body,
              style: text.bodySmall?.copyWith(
                height: 1.5,
                color: granted
                    ? scheme.onSecondaryContainer.withValues(alpha: 0.85)
                    : scheme.onSurfaceVariant,
              )),
          if (!granted) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(132, 48),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                onPressed: onPressed,
                child: Text(button),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
