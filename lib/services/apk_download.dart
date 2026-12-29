import 'dart:io';

import 'package:http/http.dart' as http;

/// The one way an APK is fetched, for our own update and for our other apps.
/// Throws when the download does not arrive whole; [file] is then left behind
/// for the caller to delete.
Future<void> downloadApk(
  http.Client client,
  String url,
  File file, {
  void Function(double progress)? onProgress,
}) async {
  if (await file.exists()) await file.delete();
  final response = await client
      .send(http.Request('GET', Uri.parse(url)))
      .timeout(const Duration(seconds: 30));
  if (response.statusCode != 200) {
    throw HttpException('HTTP ${response.statusCode}');
  }
  final total = response.contentLength ?? 0;
  var received = 0;
  final sink = file.openWrite();
  try {
    // A connection that goes quiet fails instead of hanging forever.
    await for (final chunk
        in response.stream.timeout(const Duration(seconds: 45))) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) onProgress?.call(received / total);
    }
  } finally {
    await sink.close();
  }
  if (total > 0 && received != total) throw const HttpException('incomplete');
}
