import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'system_channel.dart';
import 'update_service.dart';

/// Usage numbers and feedback, sent to the yahia-insider project over REST
/// with an anonymous sign-in. The shape is shared by all our apps (family.md
/// §2-ب; reference: Insider.kt in tathbeet). No names and no content: counted
/// on the phone, sent when there is a connection.
class Insider {
  static const _app = 'miqat';
  static const _key = 'AIzaSyAae9Ez8L_84uFuBcewo6KubaSoK3RL7_o';
  static const _docs =
      'https://firestore.googleapis.com/v1/projects/yahia-insider/databases/(default)/documents';

  /// Screenshot builds must never write to the real project.
  static bool sendingEnabled = !const bool.fromEnvironment('SCREENS');
  @visibleForTesting
  static http.Client client = http.Client();

  static SharedPreferences? _prefs;
  static int _version = 0;
  static String _device = '';
  static String _phone = '';
  static String _screen = 'main';
  static final Stopwatch _clock = Stopwatch()..start();
  static int? _since; // null = not in front of the user
  static int? _leftAt;
  static String? _idToken;
  static DateTime _tokenUntil = DateTime(0);
  static Future<void>? _sending;
  static UpdatePhase _lastPhase = UpdatePhase.idle;
  static String? _shownVersion;

  static Future<void> init() async {
    if (_prefs != null) return;
    final p = await SharedPreferences.getInstance();
    final info = await SystemChannel.appInfo();
    _version = int.tryParse(info['code'] ?? '') ?? 0;
    _device = info['device'] ?? '';
    _prefs = p;
    final last = p.getInt('insider_version') ?? 0;
    if (_version != 0 && last != _version) {
      await p.setInt('insider_version', _version);
      if (last != 0) count('update_installed');
    }
    UpdateService.state.addListener(_onUpdate);
  }

  static void _onUpdate() {
    final s = UpdateService.state.value;
    final phase = s.phase;
    if (phase == _lastPhase) return;
    if (phase == UpdatePhase.available && _shownVersion != s.version) {
      _shownVersion = s.version;
      count('update_shown');
    }
    if ((phase == UpdatePhase.downloading &&
            _lastPhase != UpdatePhase.needsPermission) ||
        phase == UpdatePhase.needsPermission) {
      count('update_tapped');
    }
    if (phase == UpdatePhase.installing) count('update_downloaded');
    if (phase == UpdatePhase.failed &&
        (_lastPhase == UpdatePhase.downloading ||
            _lastPhase == UpdatePhase.installing)) {
      count('update_failed');
    }
    _lastPhase = phase;
  }

  static String _date([DateTime? d]) {
    final t = d ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}';
  }

  static void _edit(void Function(Map<String, dynamic> day) change,
      [String? date]) {
    final p = _prefs;
    if (p == null) return;
    final key = 'insider_day_${date ?? _date()}';
    final day = jsonDecode(p.getString(key) ??
            '{"seconds":0,"screens":{},"counts":{}}')
        as Map<String, dynamic>;
    change(day);
    day['dirty'] = true;
    day['stamp'] = (day['stamp'] as int? ?? 0) + 1;
    p.setString(key, jsonEncode(day));
  }

  static void count(String name, {int n = 1, String? date}) => _edit((day) {
        final c = day['counts'] as Map<String, dynamic>;
        c[name] = (c[name] as int? ?? 0) + n;
      }, date);

  /// The signed-in email (empty = none). Only its hash is kept.
  static void user(String email) {
    final hash = email.trim().isEmpty
        ? ''
        : sha256
            .convert(
                utf8.encode('yahia-insider:${email.trim().toLowerCase()}'))
            .toString();
    _prefs?.setString('insider_user', hash);
  }

  static void _tick() {
    final since = _since;
    if (since == null) return;
    final seconds = (_clock.elapsedMilliseconds - since) ~/ 1000;
    if (seconds <= 0) return;
    _since = since + seconds * 1000;
    _edit((day) {
      day['seconds'] = (day['seconds'] as int) + seconds;
      final s = day['screens'] as Map<String, dynamic>;
      s[_screen] = (s[_screen] as int? ?? 0) + seconds;
    });
  }

  static String get currentScreen => _screen;

  static void screen(String name) {
    _tick();
    _screen = name;
  }

  static Future<void> start() async {
    await init();
    if (_since != null) return;
    final now = _clock.elapsedMilliseconds;
    _since = now;
    // A quick return is not a new open.
    if (_leftAt == null || now - _leftAt! > 30000) count('open');
    unawaited(flush());
  }

  static void stop() {
    if (_since == null) return;
    _tick();
    _since = null;
    _leftAt = _clock.elapsedMilliseconds;
    unawaited(flush());
  }

  static Future<Directory> _feedbackDir() async => Directory(
          '${(await getApplicationSupportDirectory()).path}/feedback')
      .create(recursive: true);

  static String _uuid() {
    final r = Random.secure();
    return List.generate(
        16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  static String _cut(String s, int n) => s.length <= n ? s : s.substring(0, n);

  /// Kept on the phone, sent now or when there is a connection.
  static Future<void> feedback(
      String type, String text, String email, String image) async {
    await init();
    final doc = {
      'app': _app,
      'version': _version,
      'type': type,
      'text': _cut(text, 4000),
      'email': _cut(email, 200),
      'image': image,
      'device': _cut(_device, 100),
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
    final dir = await _feedbackDir();
    await File('${dir.path}/${_uuid()}.json').writeAsString(jsonEncode(doc));
    count('feedback_sent');
    unawaited(flush());
  }

  /// Adhans that rang (or were dropped for being late) while the app was
  /// closed are counted by the phone side; fold them into their days.
  static Future<void> _takeNative() async {
    final raw = await SystemChannel.takeUsage();
    for (final e in raw.entries) {
      final parts = e.key.split('|');
      if (parts.length == 2) count(parts[1], n: e.value, date: parts[0]);
    }
  }

  static Future<void> flush() =>
      _sending ??= _flush().whenComplete(() => _sending = null);

  static Future<void> _flush() async {
    await init();
    try {
      await _takeNative();
    } catch (_) {}
    if (!sendingEnabled) return;
    try {
      await sendFeedbackFiles(await _feedbackDir());
    } catch (_) {}
    try {
      await sendDays();
    } catch (_) {}
  }

  /// Anonymous sign-in: (token, device id).
  static Future<(String, String)> _signIn() async {
    final p = _prefs!;
    final uid = p.getString('insider_uid');
    if (_idToken != null && uid != null && DateTime.now().isBefore(_tokenUntil)) {
      return (_idToken!, uid);
    }
    final refresh = p.getString('insider_refresh');
    if (refresh != null) {
      final r = await client.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$_key'),
          body: {'grant_type': 'refresh_token', 'refresh_token': refresh});
      if (r.statusCode == 200) {
        final o = jsonDecode(r.body) as Map<String, dynamic>;
        return _remember(o['id_token'] as String, o['refresh_token'] as String,
            o['user_id'] as String);
      }
      // 400: that anonymous account was removed, so make a new one.
      if (r.statusCode != 400) throw HttpException('token ${r.statusCode}');
    }
    final r = await client.post(
        Uri.parse(
            'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$_key'),
        headers: {'Content-Type': 'application/json'},
        body: '{"returnSecureToken":true}');
    if (r.statusCode != 200) throw HttpException('signUp ${r.statusCode}');
    final o = jsonDecode(r.body) as Map<String, dynamic>;
    return _remember(o['idToken'] as String, o['refreshToken'] as String,
        o['localId'] as String);
  }

  static Future<(String, String)> _remember(
      String token, String refresh, String uid) async {
    _idToken = token;
    _tokenUntil = DateTime.now().add(const Duration(minutes: 50));
    await _prefs!.setString('insider_refresh', refresh);
    await _prefs!.setString('insider_uid', uid);
    return (token, uid);
  }

  static Map<String, Object> _value(Object? v) {
    if (v is bool) return {'booleanValue': v};
    if (v is int) return {'integerValue': '$v'};
    if (v is Map) return {'mapValue': fields(v.cast<String, Object?>())};
    return {'stringValue': '$v'};
  }

  @visibleForTesting
  static Map<String, Object> fields(Map<String, Object?> o) =>
      {'fields': {for (final e in o.entries) e.key: _value(e.value)}};

  static Map<String, String> _auth(String token) => {
        'Content-Type': 'application/json; charset=utf-8',
        'Authorization': 'Bearer $token',
      };

  @visibleForTesting
  static Future<void> sendDays() async {
    final p = _prefs!;
    final keys = p.getKeys().where((k) => k.startsWith('insider_day_')).toList()
      ..sort();
    for (final key in keys) {
      final day = jsonDecode(p.getString(key)!) as Map<String, dynamic>;
      if (day['dirty'] != true) continue;
      final (token, uid) = await _signIn();
      final date = key.substring('insider_day_'.length);
      final counts = day['counts'] as Map<String, dynamic>;
      final doc = <String, Object?>{
        'app': _app,
        'date': date,
        'uid': uid,
        'user': p.getString('insider_user') ?? '',
        'version': _version,
        'seconds': day['seconds'] as int,
        // Miqat: the app was opened, or the adhan rang.
        'active': (counts['open'] ?? 0) > 0 || (counts['adhan_rang'] ?? 0) > 0,
        'screens': day['screens'],
        'counts': counts,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      };
      if (_phone.isEmpty) _phone = await SystemChannel.phoneId();
      final phone = {
        if (_phone.isNotEmpty) 'did': _phone,
        if (_device.isNotEmpty) 'device': _cut(_device, 100),
      };
      Future<http.Response> write(Map<String, Object?> d) => client.patch(
          Uri.parse('$_docs/usage/${_app}_${date}_$uid'),
          headers: _auth(token),
          body: jsonEncode(fields(d)));
      var r = await write({...doc, ...phone});
      // Older rules refuse the phone fields; the numbers still have to arrive.
      if (r.statusCode == 403) r = await write(doc);
      if (r.statusCode == 200) _sent(key, day['stamp'] as int? ?? 0);
    }
    final old = p.getKeys().where((k) => k.startsWith('insider_day_')).toList()
      ..sort((a, b) => b.compareTo(a));
    for (final k in old.skip(90)) {
      await p.remove(k);
    }
  }

  static void _sent(String key, int stamp) {
    final p = _prefs!;
    final raw = p.getString(key);
    if (raw == null) return;
    final day = jsonDecode(raw) as Map<String, dynamic>;
    if (day['stamp'] != stamp) return; // changed while sending
    if (key != 'insider_day_${_date()}') {
      p.remove(key);
    } else {
      day['dirty'] = false;
      p.setString(key, jsonEncode(day));
    }
  }

  @visibleForTesting
  static Future<void> sendFeedbackFiles(Directory dir) async {
    final files = dir.listSync().whereType<File>().toList()
      ..sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
    for (final f in files) {
      final doc =
          (jsonDecode(await f.readAsString()) as Map).cast<String, Object?>();
      final (token, _) = await _signIn();
      final id = f.uri.pathSegments.last.replaceAll('.json', '');
      final r = await client.post(
          Uri.parse('$_docs/feedback?documentId=$id'),
          headers: _auth(token),
          body: jsonEncode(fields(doc)));
      if (r.statusCode == 200 || r.statusCode == 409) await f.delete();
    }
  }
}
