import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/permissions_service.dart';
import '../services/system_channel.dart';

const _kDone = 'stay_alive_done';

Future<bool> stayAliveDone() async =>
    (await SharedPreferences.getInstance()).getBool(_kDone) ?? false;

/// One page that takes the user to every setting that keeps the app from
/// being killed by the phone's battery manager, one tap each.
class StayAliveScreen extends StatefulWidget {
  const StayAliveScreen({super.key});

  @override
  State<StayAliveScreen> createState() => _StayAliveScreenState();
}

class _StayAliveScreenState extends State<StayAliveScreen> with WidgetsBindingObserver {
  bool _battery = false;
  bool _listener = false;
  bool _keep = true;
  final Set<int> _opened = {};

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
    final b = await PermissionsService.gateway.batteryUnrestricted();
    final k = await SystemChannel.keepAliveOn();
    final l = await SystemChannel.listenerEnabled();
    if (mounted) setState(() {
      _listener = l;
      _battery = b;
      _keep = k;
    });
  }

  Future<void> _finish() async {
    await (await SharedPreferences.getInstance()).setBool(_kDone, true);
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget _step(int n, String title, String body, String button, Future<void> Function() onTap,
      {bool? done}) {
    final scheme = Theme.of(context).colorScheme;
    final ok = done ?? _opened.contains(n);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: ok ? scheme.primary : scheme.surfaceContainerHighest,
              child: ok
                  ? Icon(Icons.check_rounded, size: 18, color: scheme.onPrimary)
                  : Text('$n'),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          ]),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(color: scheme.onSurfaceVariant, height: 1.6)),
          const SizedBox(height: 10),
          FilledButton.tonal(onPressed: onTap, child: Text(button)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('خلّي الأذان ميتقفلش')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'موبايلات زي إنفنكس بتقفل أي تطبيق لما تعمل مسح الكل، وبتلغي معاه منبهاته. مش لازم تسيبه مفتوح، بس لازم تستثنيه. دوس على كل زرار وفعّل أذان في الشاشة اللي تفتح.',
          style: TextStyle(height: 1.7),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          value: _keep,
          title: const Text('خلّي التطبيق شغال دايماً'),
          subtitle: const Text('إشعار صغير هادي بيحمي التطبيق من القفل. موصى بيه جداً.'),
          onChanged: (v) async {
            await SystemChannel.setKeepAlive(v);
            _refresh();
          },
        ),
        _step(0, 'الوصول للإشعارات (الأهم)',
            'فعّل أذان في الشاشة اللي هتفتح. التطبيق مش هيقرأ إشعاراتك، بس أندرويد بيسيب التطبيق شغال بسببه من غير استهلاك بطارية. لو ظهر تحذير "إعدادات مقيّدة"، افتح معلومات التطبيق ← النقط التلاتة ← السماح بالإعدادات المقيّدة وارجع.',
            'افتح الإعدادات', () async {
          await SystemChannel.openListenerSettings();
        }, done: _listener),
        _step(1, 'استثناء من مسح الكل',
            'ده أهم واحد. لما تدوس مسح الكل الموبايل بيقفل التطبيقات ويلغي منبهاتها، وده اللي بيخلي الأذان يفوتك. هيفتح لك Phone Master: ضيف أذان لقايمة الاستثناء (القايمة البيضاء) أو عطّل تنظيفه. وبعدها امسح الكل زي عادتك ومش لازم تسيبه مفتوح.',
            'افتح قايمة الاستثناء', () async {
          setState(() => _opened.add(1));
          await SystemChannel.openCleanWhitelist();
        }),
        _step(2, 'التشغيل التلقائي',
            'هيفتح لك شاشة التشغيل التلقائي. فعّل أذان.',
            'افتح التشغيل التلقائي', () async {
          setState(() => _opened.add(2));
          await SystemChannel.openAutoStart();
        }),
        _step(3, 'البطارية بدون قيود',
            'اختار أذان واسمح له يشتغل في الخلفية بدون قيود.', 'افتح وسمح',
            () async {
          await PermissionsService.gateway.requestBatteryUnrestricted();
          _refresh();
        }, done: _battery),
        _step(4, 'لو مفيش استثناء عندك: قفل التطبيق',
            'لو Phone Master مفيهوش قايمة استثناء، افتح الأحدث وقفّل أذان بأيقونة القفل. القفل بيحميه من مسح الكل.',
            'تمام، عملتها', () async {
          setState(() => _opened.add(4));
        }),
        const SizedBox(height: 8),
        FilledButton(onPressed: _finish, child: const Text('خلصت، الأذان جاهز')),
      ]),
    );
  }
}
