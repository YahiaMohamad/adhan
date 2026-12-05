import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/muadhin.dart';

class DownloadService {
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

  /// Downloads the normal and the Fajr recording. Progress runs 0..1 over both.
  static Future<void> downloadBoth(Muadhin m,
      {void Function(double)? onProgress}) async {
    await _download(m.downloadUrl, m.fileName, (p) => onProgress?.call(p * 0.5));
    await _download(
        m.fajrDownloadUrl, m.fajrFileName, (p) => onProgress?.call(0.5 + p * 0.5));
  }

  static Future<String> _download(
      String url, String name, void Function(double) onProgress) async {
    final existing = await downloadedPath(name);
    if (existing != null) {
      onProgress(1);
      return existing;
    }
    final dir = await _audioDir();
    final file = File('${dir.path}/$name');
    final tmp = File('${file.path}.part');
    final client = http.Client();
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
      // Half-finished files must never look like a downloaded voice.
      await tmp.rename(file.path);
      return file.path;
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    } finally {
      client.close();
    }
  }
}
