import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'apk_download.dart';
import 'family_catalog.dart';
import 'system_channel.dart';

/// Downloads of our other apps. Kept outside the screen, so they go on when
/// the page is left.
class FamilyDownloads extends ChangeNotifier with WidgetsBindingObserver {
  FamilyDownloads._();
  static final instance = FamilyDownloads._();

  static const failedText = 'التنزيل ماكملش. جرّب تاني';

  @visibleForTesting
  http.Client Function() newClient = http.Client.new;
  @visibleForTesting
  Future<Directory> Function() folder = getTemporaryDirectory;

  final _progress = <String, double>{};
  final _errors = <String, String>{};

  /// Waiting for the "install unknown apps" switch.
  (String, AppVersion)? _waiting;

  /// Downloaded and checked while the app was in the background, where
  /// Android would not let the installer open.
  final _ready = <String, String>{};

  bool _wired = false;

  /// Null when nothing is downloading for this app.
  double? progress(String id) => _progress[id];

  /// What to say under the button, if the last try went wrong.
  String? error(String id) => _errors[id];

  void _wire() {
    if (_wired) return;
    _wired = true;
    WidgetsBinding.instance.addObserver(this);
    SystemChannel.onFamilyInstall.listen((e) {
      if (e.message == null) {
        _errors.remove(e.package);
      } else {
        _errors[e.package] = e.message!;
      }
      notifyListeners();
    });
  }

  /// Downloads, checks and hands the file to Android's installer.
  Future<void> start(String id, AppVersion v) async {
    _wire();
    if (_progress.containsKey(id)) return;
    _errors.remove(id);
    // First time only, exactly as for our own update.
    if (!await SystemChannel.canInstallPackages()) {
      _waiting = (id, v);
      notifyListeners();
      await SystemChannel.openInstallSettings();
      return;
    }
    _progress[id] = 0;
    notifyListeners();
    File? file;
    try {
      final dir = Directory('${(await folder()).path}/family');
      await dir.create(recursive: true);
      file = File('${dir.path}/$id.apk');
      final client = newClient();
      try {
        await downloadApk(client, v.url, file, onProgress: (p) {
          if (p - (_progress[id] ?? 0) < 0.01) return;
          _progress[id] = p;
          notifyListeners();
        });
      } finally {
        client.close();
      }
      // The file must be the published one, and really be that app.
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != v.sha256.toLowerCase() ||
          await SystemChannel.apkPackage(file.path) != id) {
        throw const FormatException('not the expected file');
      }
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        await _install(id, file.path);
      } else {
        _ready[id] = file.path;
      }
    } catch (_) {
      _errors[id] = failedText;
      try {
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
    } finally {
      _progress.remove(id);
      notifyListeners();
    }
  }

  Future<void> _install(String id, String path) async {
    if (!await SystemChannel.installApk(path, package: id)) {
      _errors[id] = failedText;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(resume());
  }

  @visibleForTesting
  Future<void> resume() async {
    for (final e in Map.of(_ready).entries) {
      _ready.remove(e.key);
      await _install(e.key, e.value);
    }
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null && await SystemChannel.canInstallPackages()) {
      await start(waiting.$1, waiting.$2);
    }
    notifyListeners();
  }
}
