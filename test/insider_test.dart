import 'dart:convert';
import 'dart:io';

import 'package:adhan_app/services/insider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a day and a feedback are sent in the agreed shape', () async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('adhan/system'),
            (call) async {
      if (call.method == 'appInfo') {
        return {'code': '25', 'device': 'Test phone, Android 14'};
      }
      return null;
    });
    final sent = <http.Request>[];
    Insider.client = MockClient((r) async {
      sent.add(r);
      if (r.url.host == 'identitytoolkit.googleapis.com') {
        return http.Response(
            '{"idToken":"T","refreshToken":"R","localId":"U"}', 200);
      }
      return http.Response('{}', 200);
    });

    await Insider.init();
    Insider.user('  Someone@Example.com ');
    Insider.count('open');
    await Insider.sendDays();

    final day = sent.last;
    expect(day.method, 'PATCH');
    expect(day.url.toString(), contains('/documents/usage/miqat_'));
    expect(day.url.toString(), endsWith('_U'));
    expect(day.headers['Authorization'], 'Bearer T');
    final f = (jsonDecode(day.body) as Map)['fields'] as Map;
    expect(f.keys.toSet(), {
      'app', 'date', 'uid', 'user', 'version', 'seconds', 'active',
      'screens', 'counts', 'updatedAt', 'device'
    });
    expect(f['app'], {'stringValue': 'miqat'});
    expect(f['version'], {'integerValue': '25'});
    expect(f['active'], {'booleanValue': true});
    expect((f['user'] as Map)['stringValue'], hasLength(64));
    expect(f['counts'], {
      'mapValue': {
        'fields': {
          'open': {'integerValue': '1'}
        }
      }
    });

    // Nothing changed, so nothing is sent again.
    final n = sent.length;
    await Insider.sendDays();
    expect(sent.length, n);

    final dir = Directory.systemTemp.createTempSync();
    File('${dir.path}/abc.json').writeAsStringSync(jsonEncode({
      'app': 'miqat', 'version': 25, 'type': 'idea', 'text': 'x',
      'email': '', 'image': '', 'device': 'd', 'createdAt': 1
    }));
    await Insider.sendFeedbackFiles(dir);
    expect(sent.last.method, 'POST');
    expect(sent.last.url.query, 'documentId=abc');
    expect(dir.listSync(), isEmpty);
  });
}
