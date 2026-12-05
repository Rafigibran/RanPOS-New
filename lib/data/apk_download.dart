import 'dart:async';
import 'dart:io';

/// Thrown when the user cancels a download. The dialog treats
/// it as a silent close, never an error.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Progress callback: bytes received so far, and the total when
/// the server reports one.
typedef DownloadProgress = void Function(int received, int? total);

/// Downloads a file with progress reporting, following redirects
/// the way a browser would for a GitHub release asset link. A
/// failed or cancelled download never leaves a partial file
/// behind.
class ApkDownloader {
  ApkDownloader({HttpClient Function()? createClient})
    : _createClient = createClient ?? HttpClient.new;

  final HttpClient Function() _createClient;
  HttpClient? _client;
  bool _cancelled = false;

  Future<File> download({
    required Uri url,
    required File destination,
    DownloadProgress? onProgress,
  }) async {
    _cancelled = false;
    final client = _createClient();
    _client = client;
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(url);
      request.headers.set('User-Agent', 'RanPOS');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('Server returned ${response.statusCode}');
      }
      final total = response.contentLength < 0 ? null : response.contentLength;
      final sink = destination.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          if (_cancelled) throw const DownloadCancelled();
          received += chunk.length;
          sink.add(chunk);
          onProgress?.call(received, total);
        }
      } finally {
        await sink.close();
      }
      if (_cancelled) throw const DownloadCancelled();
      return destination;
    } catch (_) {
      try {
        if (await destination.exists()) await destination.delete();
      } catch (_) {}
      if (_cancelled) throw const DownloadCancelled();
      rethrow;
    } finally {
      _client = null;
      client.close(force: true);
    }
  }

  /// Stops an in-progress download. The download future
  /// completes with [DownloadCancelled] and the partial file
  /// is deleted.
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }
}
