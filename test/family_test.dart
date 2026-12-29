import 'dart:convert';
import 'dart:io';

import 'package:adhan_app/screens/publisher_screen.dart';
import 'package:adhan_app/services/family_catalog.dart';
import 'package:adhan_app/services/family_downloads.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final app = FamilyApp.fromJson({
  'id': 'com.mashhood.app',
  'name': 'مشهود',
  'apk': 'https://github.com/YahiaMohamad/mashhood/releases/latest',
});

const url = 'https://github.com/YahiaMohamad/x/releases/download/v1/x.apk';
final bytes = utf8.encode('an apk');
final good = sha256.convert(bytes).toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var inApk = app.id;
  final installed = <Object?>[];
  late Directory dir;
  final downloads = FamilyDownloads.instance;

  setUp(() {
    inApk = app.id;
    installed.clear();
    dir = Directory.systemTemp.createTempSync('family');
    downloads.folder = () async => dir;
    downloads.newClient =
        () => MockClient((r) async => http.Response.bytes(bytes, 200));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('adhan/system'),
            (call) async {
      switch (call.method) {
        case 'canInstallPackages':
          return true;
        case 'apkPackage':
          return inApk;
        case 'installApk':
          installed.add((call.arguments as Map)['package']);
          return true;
      }
      return null;
    });
  });

  tearDown(() => dir.deleteSync(recursive: true));

  File apk() => File('${dir.path}/family/${app.id}.apk');

  test('a good file goes to the installer under the card\'s package', () async {
    await downloads.start(app.id, AppVersion(5, url, good.toUpperCase()));
    expect(installed, [app.id]);
    expect(downloads.error(app.id), isNull);
    expect(downloads.progress(app.id), isNull);
  });

  test('a wrong hash is deleted and never installed', () async {
    await downloads.start(app.id, AppVersion(5, url, 'a' * 64));
    expect(installed, isEmpty);
    expect(apk().existsSync(), isFalse);
    expect(downloads.error(app.id), FamilyDownloads.failedText);
  });

  test('another package inside the file is deleted and never installed',
      () async {
    inApk = 'com.evil.app';
    await downloads.start(app.id, AppVersion(5, url, good));
    expect(installed, isEmpty);
    expect(apk().existsSync(), isFalse);
    expect(downloads.error(app.id), FamilyDownloads.failedText);
  });

  test('a failed download says so', () async {
    downloads.newClient =
        () => MockClient((r) async => http.Response('no', 404));
    await downloads.start(app.id, AppVersion(5, url, good));
    expect(installed, isEmpty);
    expect(downloads.error(app.id), FamilyDownloads.failedText);
  });

  test('only files of our own account are accepted', () {
    final v = AppVersion.parse(jsonEncode({
      'a': {'versionCode': 1, 'url': url, 'sha256': good},
      'b': {'versionCode': 1, 'url': 'https://evil.com/x.apk', 'sha256': good},
      'c': {
        'versionCode': 1,
        'url': 'https://github.com/YahiaMohamad/../evil/x.apk',
        'sha256': good
      },
      'd': {'versionCode': '1', 'url': url, 'sha256': good},
    }));
    expect(v.keys, ['a']);
    expect(AppVersion.parse('<html>'), isEmpty);
  });

  Future<void> show(WidgetTester t, int code, AppVersion? latest) =>
      t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: FamilyActions(app: app, installed: code, latest: latest))));

  testWidgets('the button follows what is on the phone', (t) async {
    const latest = AppVersion(5, url, 'x');

    await show(t, 0, latest);
    expect(find.text('نزّل'), findsOneWidget);
    expect(find.text('افتح'), findsNothing);

    await show(t, 4, latest);
    expect(find.text('حدّث'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'افتح'), findsOneWidget);

    await show(t, 5, latest);
    expect(find.text('افتح'), findsOneWidget);
    expect(find.text('حدّث'), findsNothing);

    await show(t, 1, null);
    expect(find.text('افتح'), findsOneWidget);
    await show(t, 0, null);
    expect(find.text('نزّل'), findsOneWidget);
  });
}
