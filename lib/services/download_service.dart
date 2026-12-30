import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/muadhin.dart';

/// What of a voice is on the phone.
enum VoiceFiles { none, partial, all }

class DownloadService {
  @visibleForTesting
  static http.Client Function() newClient = http.Client.new;

  static Future<Directory> _audioDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/adhan_audio');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Absolute path if the file exists, else null. The single check for
  /// "is this downloaded".
  static Future<String?> downloadedPath(String fileName) async {
    final dir = await _audioDir();
    final f = File('${dir.path}/$fileName');
    return await f.exists() ? f.path : null;
  }

  /// Both recordings (normal and Fajr) are on the phone.
  static Future<bool> isDownloaded(Muadhin m) async =>
      await downloadedPath(m.fileName) != null &&
      await downloadedPath(m.fajrFileName) != null;

  /// Puts the default voice, which comes inside the app, where downloads go.
  static Future<void> installBundled() async {
    final m = Muadhin.defaultList.first;
    final dir = await _audioDir();
    for (final (asset, name) in [
      ('assets/voices/qatami.mp3', m.fileName),
      ('assets/voices/fajr_haram.mp3', m.fajrFileName),
    ]) {
      final file = File('${dir.path}/$name');
      if (await file.exists()) continue;
      final data = await rootBundle.load(asset);
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true);
      await tmp.rename(file.path);
    }
  }

  /// What is downloading now (voice id to 0..1). It lives here, not in a
  /// screen, so it goes on when the list is closed.
  static final progress = ValueNotifier<Map<String, double>>(const {});

  static final _clients = <String, http.Client>{};
  static final _running = <String, Future<void>>{};

  static void _report(String id, double? value) {
    final map = {...progress.value};
    value == null ? map.remove(id) : map[id] = value;
    progress.value = map;
  }

  /// «وقّف»: what already arrived whole is kept.
  static void stop(String id) => _clients.remove(id)?.close();

  /// How much of a voice is on the phone, read from the files themselves.
  static Future<VoiceFiles> filesOf(Muadhin m) async {
    final n = (await downloadedPath(m.fileName) != null ? 1 : 0) +
        (await downloadedPath(m.fajrFileName) != null ? 1 : 0);
    return switch (n) {
      0 => VoiceFiles.none,
      1 => VoiceFiles.partial,
      _ => VoiceFiles.all,
    };
  }

  /// Downloads the normal and the Fajr recording. Progress runs 0..1 over both.
  /// Asking again while it runs joins the same download.
  static Future<void> downloadBoth(Muadhin m) =>
      _running[m.id] ??= _both(m).whenComplete(() {
        _running.remove(m.id);
        _clients.remove(m.id)?.close();
        _report(m.id, null);
      });

  static Future<void> _both(Muadhin m) async {
    final client = _clients[m.id] = newClient();
    _report(m.id, 0);
    await _download(client, m.downloadUrl, m.fileName,
        (p) => _report(m.id, p * 0.5));
    await _download(client, m.fajrDownloadUrl, m.fajrFileName,
        (p) => _report(m.id, 0.5 + p * 0.5));
  }

  static Future<bool> _looksLikeMp3(File f) async {
    final len = await f.length();
    if (len < 30 * 1024) return false;
    final raf = await f.open();
    try {
      final h = await raf.read(3);
      if (h.length < 3) return false;
      final id3 = h[0] == 0x49 && h[1] == 0x44 && h[2] == 0x33; // "ID3"
      final sync = h[0] == 0xFF && (h[1] & 0xE0) == 0xE0; // MPEG frame
      return id3 || sync;
    } finally {
      await raf.close();
    }
  }

  /// Removes any saved recording that is not a valid MP3 (from older builds).
  static Future<void> purgeInvalid() async {
    final dir = await _audioDir();
    await for (final e in dir.list()) {
      if (e is File && e.path.endsWith('.mp3') && !await _looksLikeMp3(e)) {
        await e.delete();
      }
    }
  }

  static Future<String> _download(http.Client client, String url, String name,
      void Function(double) onProgress) async {
    final existing = await downloadedPath(name);
    if (existing != null) {
      onProgress(1);
      return existing;
    }
    final dir = await _audioDir();
    final file = File('${dir.path}/$name');
    final tmp = File('${file.path}.part');
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('فشل التحميل: ${response.statusCode}');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = tmp.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
      } finally {
        await sink.close();
      }
      // A real adhan is an MP3 of at least tens of KB. An error page saved
      // under an .mp3 name would ring as silence, so refuse it.
      if (!await _looksLikeMp3(tmp)) {
        throw Exception('الملف مش صوت صالح');
      }
      // Half-finished files must never look like a downloaded voice.
      await tmp.rename(file.path);
      return file.path;
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }
}
