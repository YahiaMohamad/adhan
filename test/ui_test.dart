import 'dart:io';

import 'package:adhan_app/models/muadhin.dart';
import 'package:adhan_app/screens/home_screen.dart';
import 'package:adhan_app/screens/publisher_screen.dart';
import 'package:adhan_app/screens/settings_screen.dart';
import 'package:adhan_app/services/download_service.dart';
import 'package:adhan_app/services/settings_service.dart';
import 'package:adhan_app/theme/app_theme.dart';
import 'package:adhan_app/widgets/home_footer.dart';
import 'package:adhan_app/widgets/muadhin_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUpAll(() async {
    // The real font, so the narrow-screen checks measure what the phone draws.
    final loader = FontLoader('Plex');
    for (final w in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  setUp(() {
    // A load left unfinished by one test must not be handed to the next.
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('ui');
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => dir.path);
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (_) async => 1);
    messenger.setMockMethodCallHandler(
        const MethodChannel('adhan/system'), (_) async => null);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> show(WidgetTester t, Widget screen,
      {double scale = 1, ThemeData? theme}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(
            textDirection: TextDirection.rtl, child: child!),
      ),
      home: screen,
    ));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> close(WidgetTester t) => t.pumpWidget(const SizedBox());

  testWidgets('home: feedback then settings, settings last, no bottom bar',
      (t) async {
    await show(t, const HomeScreen());
    final feedback = find.byIcon(Icons.chat_bubble_outline);
    final settings = find.byIcon(Icons.settings_outlined);
    expect(feedback, findsOneWidget);
    expect(settings, findsOneWidget);
    // Right to left: the last one is the leftmost.
    expect(t.getCenter(settings).dx, lessThan(t.getCenter(feedback).dx));
    expect(find.byType(NavigationBar), findsNothing);
    await close(t);
  });

  testWidgets('settings: the two cards come first, and no gear here', (t) async {
    await show(t, const SettingsScreen());
    expect(find.text('ابعت رأيك'), findsOneWidget);
    expect(find.text('تطبيقاتنا'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    expect(find.byTooltip('ابعت رأيك أو مشكلة'), findsOneWidget);
    expect(t.getTopLeft(find.text('تطبيقاتنا')).dy, lessThan(200));
    await close(t);
  });

  testWidgets('the publisher comes first on its page, not on our apps',
      (t) async {
    // The catalog is read from disk and the bundle: give real IO a moment.
    Future<void> load() async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await show(t, const PublisherScreen(title: 'عن الناشر'));
    await load();
    final who = find.textContaining('يحيى محمد');
    expect(who, findsOneWidget);
    expect(t.getTopLeft(who).dy, lessThan(200));
    expect(find.textContaining('بنعدّ أرقام'), findsNothing);
    await close(t);
    await show(t, const PublisherScreen());
    await load();
    expect(find.text('تثبيت'), findsOneWidget);
    expect(find.textContaining('يحيى محمد'), findsNothing);
    await close(t);
  });

  testWidgets('the footer: ours lit when on the phone, marked when not',
      (t) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('adhan/system'),
        (call) async => call.method == 'installedVersion'
            ? (call.arguments == 'com.tathbeet.app' ? 5 : 0)
            : null);
    await show(
        t, Scaffold(body: ListView(children: const [HomeFooter()])));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    for (final name in ['تثبيت', 'مشهود', 'طمأنينة', 'مثقال']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.byIcon(Icons.download_rounded), findsNWidgets(3));
    expect(find.text('عن الناشر'), findsOneWidget);
    await close(t);
  });

  testWidgets('trial builds are off until switched on', (t) async {
    await show(t, const SettingsScreen());
    await t.scrollUntilVisible(find.text('النسخ التجريبية'), 300,
        scrollable: find.byType(Scrollable).first);
    final row = find.widgetWithText(SwitchListTile, 'النسخ التجريبية');
    expect(t.widget<SwitchListTile>(row).value, isFalse);
    await close(t);
  });

  for (final dark in [false, true]) {
    testWidgets('nothing overflows at 360dp and the largest font, dark $dark',
        (t) async {
      final theme = dark ? AppTheme.dark : AppTheme.light;
      await show(t, const HomeScreen(), scale: 2, theme: theme);
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -400));
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      await show(t, const SettingsScreen(), scale: 2, theme: theme);
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -500));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      await close(t);
    });
  }

  testWidgets('a voice says what is on the phone', (t) async {
    Widget card(VoiceFiles files, [double? progress]) => Scaffold(
          body: VoiceStatus(
            files: files,
            progress: progress,
            bytes: 3 * 1024 * 1024,
            onDownload: () {},
            onStop: () {},
          ),
        );
    await show(t, card(VoiceFiles.none));
    expect(find.text('نزّل'), findsOneWidget);
    expect(find.text('٣٫٠ م.ب'), findsOneWidget);
    await show(t, card(VoiceFiles.partial));
    expect(find.text('كمّل'), findsOneWidget);
    await show(t, card(VoiceFiles.none, 0.45));
    expect(find.text('وقّف'), findsOneWidget);
    expect(find.text('٤٥٪'), findsOneWidget);
    await show(t, card(VoiceFiles.all));
    expect(find.text('نزّل'), findsNothing);
    expect(find.text('كمّل'), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  test('the files decide the state, and downloads survive a restart', () async {
    final m = Muadhin.byId('alafasy');
    final mp3 = [0x49, 0x44, 0x33, ...List.filled(40 * 1024, 0)];
    var fajrWorks = false;
    DownloadService.newClient = () => MockClient((r) async =>
        r.url.path.contains('fajr') && !fajrWorks
            ? http.Response('no', 500)
            : http.Response.bytes(mp3, 200));

    expect(await DownloadService.filesOf(m), VoiceFiles.none);
    await expectLater(DownloadService.downloadBoth(m), throwsA(anything));
    expect(await DownloadService.filesOf(m), VoiceFiles.partial);
    expect(DownloadService.progress.value, isEmpty);

    fajrWorks = true;
    await DownloadService.downloadBoth(m);
    expect(await DownloadService.filesOf(m), VoiceFiles.all);
  });

  testWidgets('Fajr is picked apart from the other prayers', (t) async {
    // Never picked: follows the muadhin, and says whose voice is heard.
    var f = await SettingsService.getFajrSound();
    expect(f.fileName, Muadhin.byId('qatami').fajrFileName);
    expect(f.label, Muadhin.byId('madina').nameArabic);

    await SettingsService.setFajrSound('alafasy');
    f = await SettingsService.getFajrSound();
    expect(f.fileName, 'adhan_alafasy_fajr.mp3');
    // Changing the muadhin leaves the Fajr choice alone.
    await SettingsService.setMuadhin('husary');
    expect((await SettingsService.getFajrSound()).id, 'alafasy');
    // Any voice's normal adhan can be used at Fajr too.
    await SettingsService.setFajrSound('husary:normal');
    expect((await SettingsService.getFajrSound()).fileName, 'adhan_husary.mp3');

    await show(t, const Scaffold(body: MuadhinSheet(fajr: true)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('أذان الفجر'), findsOneWidget);
    expect(find.text('فيها «الصلاة خير من النوم»'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });
}
