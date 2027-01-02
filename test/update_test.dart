import 'dart:convert';

import 'package:adhan_app/services/next_prayer_sync.dart';
import 'package:adhan_app/services/update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'https://github.com/YahiaMohamad/adhan/releases/download';

String build(int code, String name) => jsonEncode({
      'versionCode': code,
      'versionName': name,
      'apkUrl': '$_base/v$name/miqat.apk',
      'sha256': 'ab',
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('adhan/system'),
            (call) async => call.method == 'installedVersion' ? 6040 : null);
    UpdateService.newClient = () => MockClient((r) async => http.Response(
        r.url.path.contains('/beta/')
            ? build(6050, '2.5.0')
            : build(6040, '2.4.0'),
        200));
    await UpdateService.setBeta(false);
  });

  test('without trial builds only the public release is seen', () async {
    expect(await UpdateService.beta(), isFalse);
    await UpdateService.check(manual: true);
    expect(UpdateService.state.value.phase, UpdatePhase.upToDate);
  });

  test('with them the newer of the two is offered', () async {
    await UpdateService.setBeta(true);
    await UpdateService.check(manual: true);
    expect(UpdateService.state.value.phase, UpdatePhase.available);
    expect(UpdateService.state.value.version, '2.5.0');
  });

  test('a file from anywhere else is not a build', () {
    expect(
        BuildInfo.parse(
            build(1, '1.0.0').replaceAll('YahiaMohamad/adhan', 'x/y')),
        isNull);
    expect(BuildInfo.parse('<html>'), isNull);
  });

  test('the widget is given the whole of today, passed prayers too', () async {
    String? sent;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('adhan/system'),
            (call) async {
      if (call.method == 'setSchedule') sent = call.arguments as String;
      return null;
    });
    await NextPrayerSync.push();
    final list = jsonDecode(sent!) as List;
    expect(list.length, 180);
    final first = DateTime.fromMillisecondsSinceEpoch(list.first['s'] as int);
    expect(first.day, DateTime.now().day);
    expect(list.first['n'], 'الفجر');
  });

  test('no update with the adhan about to ring or ringing', () {
    final now = DateTime(2027, 1, 1, 12);
    bool near(int sincePrevious, int toNext) => UpdateService.nearAdhan(
        now,
        now.subtract(Duration(minutes: sincePrevious)),
        now.add(Duration(minutes: toNext)));
    expect(near(60, 2), isTrue);
    expect(near(4, 120), isTrue);
    expect(near(60, 60), isFalse);
  });
}
