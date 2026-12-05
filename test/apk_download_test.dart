import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/apk_download.dart';

void main() {
  late HttpServer server;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  });

  tearDown(() async {
    await server.close(force: true);
  });

  Uri url(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

  test('downloads all bytes and reports progress', () async {
    final body = List.generate(100000, (i) => i % 256);
    server.listen((request) {
      request.response.headers.contentLength = body.length;
      request.response.add(body);
      request.response.close();
    });
    final dir = await Directory.systemTemp.createTemp('ranpos_dl');
    try {
      final destination = File('${dir.path}/x.apk');
      final seen = <List<int>>[];
      final file = await ApkDownloader().download(
        url: url('/x.apk'),
        destination: destination,
        onProgress: (received, total) => seen.add([received, total ?? -1]),
      );
      expect(await file.readAsBytes(), body);
      expect(seen.last, [100000, 100000]);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('a server error leaves no partial file', () async {
    server.listen((request) {
      request.response.statusCode = HttpStatus.notFound;
      request.response.close();
    });
    final dir = await Directory.systemTemp.createTemp('ranpos_dl');
    try {
      final destination = File('${dir.path}/x.apk');
      await expectLater(
        ApkDownloader().download(url: url('/x.apk'), destination: destination),
        throwsA(isA<HttpException>()),
      );
      expect(await destination.exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('cancel deletes the partial file', () async {
    server.listen((request) async {
      try {
        request.response.headers.contentLength = 100000;
        request.response.add(List.filled(1000, 1));
        await request.response.flush();
        await Future<void>.delayed(const Duration(seconds: 5));
        request.response.add(List.filled(99000, 1));
        await request.response.close();
      } catch (_) {}
    });
    final dir = await Directory.systemTemp.createTemp('ranpos_dl');
    try {
      final destination = File('${dir.path}/x.apk');
      final downloader = ApkDownloader();
      await expectLater(
        downloader.download(
          url: url('/x.apk'),
          destination: destination,
          onProgress: (_, __) => downloader.cancel(),
        ),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(await destination.exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
