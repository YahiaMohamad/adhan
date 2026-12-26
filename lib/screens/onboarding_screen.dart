import 'package:flutter/material.dart';

import '../models/muadhin.dart';
import '../services/account.dart';
import '../services/alarm_service.dart';
import '../services/insider.dart';
import '../services/permissions_service.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import '../theme/app_theme.dart';
import '../widgets/brand.dart';
import '../widgets/muadhin_sheet.dart';

/// First launch: four short pages, ending with the one-time permissions.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});
  final VoidCallback onFinished;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  final _pages = PageController();
  int _page = 0;
  PermissionSnapshot? _snap;
  bool _hasAudio = false;
  Muadhin? _muadhin;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Insider.screen('onboarding');
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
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
    final m = await SettingsService.getMuadhin();
    if (mounted) {
      setState(() {
        _snap = snap;
        _hasAudio = audio;
        _muadhin = m;
      });
    }
  }

  void _next() => _pages.nextPage(
      duration: const Duration(milliseconds: 280), curve: Curves.easeOut);

  Future<void> _pickVoice() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const MuadhinSheet(),
    );
    await _refresh();
  }

  Future<void> _ask(Future<bool> Function() request) async {
    await request();
    await _refresh();
  }

  Future<void> _signIn() async {
    setState(() => _signingIn = true);
    final error = await Account.signIn();
    if (!mounted) return;
    setState(() => _signingIn = false);
    if (error == null) {
      await _finish();
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _skip() {
    Insider.count('signin_skipped');
    _finish();
  }

  Future<void> _finish() async {
    Insider.screen('main');
    await SettingsService.setPermissionsChecked(true);
    await SystemChannel.allowAlarmsInDnd();
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = Account.enabled ? 4 : 3;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) {
                  Insider.screen(i == 4 ? 'signin' : 'onboarding');
                  setState(() => _page = i);
                },
                children: [
                  _welcome(context),
                  _how(context),
                  _voice(context),
                  _perms(context),
                  if (Account.enabled) _account(context),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i <= last; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? scheme.primary : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(children: [
                FilledButton(
                  onPressed: _page == 4
                      ? (_signingIn ? null : _signIn)
                      : (_page == last ? _finish : _next),
                  child: Text(switch (_page) {
                    4 => 'ادخل بحساب جوجل',
                    0 => 'يلا نبدأ',
                    1 => 'تمام',
                    2 => _hasAudio ? 'كمّل' : 'بعدين',
                    _ => (_snap?.notifications ?? false) &&
                            (_snap?.exactAlarms ?? false)
                        ? (Account.enabled ? 'كمّل' : 'ابدأ')
                        : 'كمّل من غير ما أسمح',
                  }),
                ),
                if (_page == 4)
                  TextButton(onPressed: _skip, child: const Text('تخطّي')),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _frame(BuildContext context,
      {required Widget top, required String title, required String body, Widget? extra}) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 12),
      children: [
        Center(child: top),
        const SizedBox(height: 30),
        Text(title,
            textAlign: TextAlign.center,
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text(body,
            textAlign: TextAlign.center,
            style: text.bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.7)),
        if (extra != null) ...[const SizedBox(height: 22), extra],
      ],
    );
  }

  /// The name and the verse it comes from, with nothing explained.
  Widget _welcome(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final dark = scheme.brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 64, 28, 12),
      children: [
        const Center(child: BrandMark(size: 140)),
        const SizedBox(height: 18),
        Center(child: Text(Brand.name, style: brandStyle(48, scheme.primary))),
        const SizedBox(height: 44),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                  text: '\uFD3F إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا '),
              TextSpan(
                  text: 'مَّوْقُوتًا',
                  style: TextStyle(
                      color: dark ? Brand.gold : const Color(0xFFA87614))),
              const TextSpan(text: ' \uFD3E'),
            ],
          ),
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 26,
              height: 2.2,
              color: scheme.onSurface),
        ),
        const SizedBox(height: 10),
        Text('النساء ١٠٣',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  Widget _how(BuildContext context) {
    Widget item(IconData icon, String t, String b) {
      final scheme = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
                color: scheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(icon, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text(b,
                  style: text.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
            ]),
          ),
        ]),
      );
    }

    return _frame(
      context,
      top: const BrandMark(size: 84),
      title: 'بيشتغل زي المنبه',
      body: 'مفيش حاجة تعملها كل يوم.',
      extra: Column(children: [
        item(Icons.lock_clock_rounded, 'والشاشة مقفولة',
            'الشاشة بتنوّر وبيظهر زرار إيقاف.'),
        item(Icons.volume_up_rounded, 'بصوت المنبه',
            'بيشتغل حتى لو الموبايل صامت أو على عدم الإزعاج.'),
        item(Icons.wifi_off_rounded, 'من غير نت',
            'المواقيت بتتحسب على جهازك بالنظام المصري.'),
      ]),
    );
  }

  Widget _voice(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return _frame(
      context,
      top: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
            color: scheme.primaryContainer, shape: BoxShape.circle),
        child: Icon(Icons.record_voice_over_rounded,
            size: 38, color: scheme.onPrimaryContainer),
      ),
      title: 'اختار المؤذن',
      body: 'هنحمّل صوت الأذان مرة واحدة، وبعدها بيشتغل من غير نت. تقدر تسمعه قبل ما تختار.',
      extra: Column(children: [
        if (_hasAudio)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Icon(Icons.check_circle_rounded, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text('المؤذن: ${_muadhin?.nameArabic ?? ''}',
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        const SizedBox(height: 10),
        FilledButton.tonal(
          onPressed: _pickVoice,
          child: Text(_hasAudio ? 'غيّر المؤذن' : 'اختار وحمّل'),
        ),
      ]),
    );
  }

  Widget _account(BuildContext context) {
    return _frame(
      context,
      top: Icon(Icons.account_circle_rounded,
          size: 84, color: Theme.of(context).colorScheme.primary),
      title: 'تدخل بحسابك؟',
      body: 'دي خطوة اختيارية، والأذان بيشتغل من غير حساب ومن غير نت. '
          'التسجيل بيخلّينا نوصلك لو اشتكيت أو طلبت حاجة، ولو مش عايز تقدر '
          'تبلّغنا من غير ما نعرف انت مين.',
    );
  }

  Widget _perms(BuildContext context) {
    final g = PermissionsService.gateway;
    final s = _snap;
    return _frame(
      context,
      top: Icon(Icons.notifications_active_rounded,
          size: 64, color: Theme.of(context).colorScheme.primary),
      title: 'آخر خطوة: الإذن',
      body: 'محتاجين إذنين عشان الأذان يشتغل في ثانيته. الباقي بتلاقيه في «جاهزية الأذان» لما تحب.',
      extra: Column(children: [
        _PermTile(
          icon: Icons.notifications_active_rounded,
          title: 'الإشعارات',
          body: 'عشان يظهر الأذان وتقدر توقفه.',
          granted: s?.notifications ?? false,
          onPressed: () => _ask(g.requestNotifications),
        ),
        _PermTile(
          icon: Icons.alarm_rounded,
          title: 'المنبهات الدقيقة',
          body: 'عشان يشتغل في ثانيته من غير تأخير.',
          granted: s?.exactAlarms ?? false,
          onPressed: () => _ask(g.requestExactAlarms),
        ),
      ]),
    );
  }
}

class _PermTile extends StatelessWidget {
  const _PermTile({
    required this.icon,
    required this.title,
    required this.body,
    required this.granted,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool granted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: granted ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Icon(icon, color: scheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text(body,
                style: text.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
          ]),
        ),
        if (granted)
          Icon(Icons.check_circle_rounded, color: scheme.primary)
        else
          FilledButton.tonal(
            style: FilledButton.styleFrom(
                minimumSize: const Size(84, 44),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            onPressed: onPressed,
            child: const Text('اسمح'),
          ),
      ]),
    );
  }
}
