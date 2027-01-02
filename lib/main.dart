import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/ringing_screen.dart';
import 'services/alarm_service.dart';
import 'services/download_service.dart';
import 'services/insider.dart';
import 'services/settings_service.dart';
import 'services/system_channel.dart';
import 'services/time_service.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';
import 'widgets/naming_verse.dart';
import 'widgets/app_bar_actions.dart';
import 'widgets/brand.dart';

final _bootClock = Stopwatch();

Future<void> main() async {
  _bootClock.start();
  WidgetsFlutterBinding.ensureInitialized();
  // Screenshot builds expose every label so the driver script can tap it.
  if (const bool.fromEnvironment('SCREENS')) {
    SemanticsBinding.instance.ensureSemantics();
  }
  // Start the engine work now but do not wait for it: the first screen must
  // appear at once, and the app finishes booting behind it.
  final boot = () async {
    await Alarm.init();
    await TimeService.init();
    try {
      await SettingsService.keepOldDefault();
      await DownloadService.installBundled();
    } catch (_) {
      // A full phone must not stop the app from opening.
    }
  }();
  final themeMode = await SettingsService.getThemeMode();
  runApp(AdhanApp(initialThemeMode: themeMode, boot: boot));
}

class AdhanApp extends StatefulWidget {
  const AdhanApp({super.key, required this.initialThemeMode, required this.boot});
  final ThemeMode initialThemeMode;
  final Future<void> boot;

  @override
  State<AdhanApp> createState() => _AdhanAppState();
}

class _AdhanAppState extends State<AdhanApp> with WidgetsBindingObserver {
  bool? _permissionsChecked;
  int? _ringingAlarmId;
  StreamSubscription<AlarmSettings>? _ringSub;
  Timer? _clockWatch;

  /// The landing page (mark, name, verse) stays long enough to be seen.
  static const _landingFor = Duration(milliseconds: 1200);
  bool _landed = false;
  Timer? _landing;
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    AppTheme.mode.value = widget.initialThemeMode;
    WidgetsBinding.instance.addObserver(this);
    _ringSub = Alarm.ringStream.stream.listen((settings) {
      _showRinging(settings.id);
    });
    // Notice the user changing the phone's clock while the app is open.
    _clockWatch = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (await TimeService.refresh() && _permissionsChecked == true) {
        await AlarmService.scheduleDailyPrayers();
      }
    });
    // Counted from the first frame, so a slow start does not eat into it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _landing = Timer(_landingFor, () {
        if (mounted) setState(() => _landed = true);
      });
    });
    widget.boot.catchError((_) {}).then((_) => _load());
    // After the first frame, so counting never slows the start.
    WidgetsBinding.instance.addPostFrameCallback((_) => Insider.start());
  }

  Future<void> _load() async {
    final checked = await SettingsService.getPermissionsChecked();
    if (!mounted) return;
    setState(() => _permissionsChecked = checked);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('MiqatBoot ready ${_bootClock.elapsedMilliseconds} ms');
    });
    // Every launch: quietly look for a newer release on GitHub.
    _catchRinging();
    // Not needed for the first screen: let it draw, then do these.
    Future<void>.delayed(const Duration(seconds: 2), () {
      UpdateService.check();
      SystemChannel.keepAliveSync(); // keeps the process alive overnight
    });
    // Every launch: arm from the phone's clock right away, then correct the
    // clock from the internet and re-arm if it moved.
    if (checked) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await _arm(full: true);
      await _completeAudio();
    }
  }

  /// A chosen voice whose Fajr recording is missing gets it quietly.
  Future<void> _completeAudio() async {
    try {
      final m = await SettingsService.getMuadhin();
      if (await DownloadService.downloadedPath(m.fileName) == null) return;
      if (await DownloadService.isDownloaded(m)) return;
      await DownloadService.downloadBoth(m);
      await AlarmService.scheduleDailyPrayers();
    } catch (_) {
      // No network right now: the next launch tries again.
    }
  }

  /// Closes any page or sheet on top, so the stop button is what is seen.
  void _showRinging(int id) {
    AlarmService.ringing = true;
    _navigator.currentState?.popUntil((r) => r.isFirst);
    setState(() => _ringingAlarmId = id);
  }

  /// The app can start because an adhan is already ringing (full-screen
  /// intent): the ring event fired before this screen existed, so ask.
  Future<void> _catchRinging() async {
    try {
      if (!await Alarm.isRinging()) return;
      for (final a in await Alarm.getAlarms()) {
        if (await Alarm.isRinging(a.id)) {
          if (mounted) _showRinging(a.id);
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _arm({required bool full}) async {
    await SystemChannel.allowAlarmsInDnd();
    final moved = await TimeService.refresh();
    if (full || moved) await AlarmService.scheduleDailyPrayers();
    final synced = await TimeService.sync();
    if (synced == true) await AlarmService.scheduleDailyPrayers();
    AlarmService.changes.value++;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) Insider.stop();
    if (state == AppLifecycleState.resumed) {
      Insider.start();
      _catchRinging();
      UpdateService.onResume();
      if (_permissionsChecked == true) _arm(full: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ringSub?.cancel();
    _clockWatch?.cancel();
    _landing?.cancel();
    super.dispose();
  }

  void _ringingStopped() {
    AlarmService.ringing = false;
    setState(() => _ringingAlarmId = null);
    AlarmService.scheduleDailyPrayers();
  }

  Widget _home() {
    final ringing = _ringingAlarmId;
    if (ringing != null) {
      return RingingScreen(alarmId: ringing, onStopped: _ringingStopped);
    }
    final checked = _permissionsChecked;
    if (checked == null || !_landed) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Brand.green, Brand.deep],
            ),
          ),
          // The mark, the name under it, the verse under the name.
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const BrandMark(size: 140, tile: false),
                const SizedBox(height: 8),
                Text(Brand.name, style: brandStyle(52, Brand.cream)),
                const SizedBox(height: 20),
                const NamingVerse(color: Brand.cream, accent: Brand.gold),
              ]),
            ),
          ),
        ),
      );
    }
    if (!checked) {
      return OnboardingScreen(
        onFinished: () {
          setState(() => _permissionsChecked = true);
          _arm(full: true);
        },
      );
    }
    return const HomeScreen();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppTheme.mode,
        builder: (context, mode, _) => _app(mode),
      );

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      title: 'ميقات',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      builder: (context, child) {
        // Dark status-bar icons on light screens, light ones on dark screens.
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: Colors.transparent),
          child: Directionality(
            textDirection: TextDirection.rtl,
            // For the «صورة الشاشة اللي كنت فيها» button in feedback.
            child: RepaintBoundary(
              key: screenKey,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: _home(),
    );
  }
}
