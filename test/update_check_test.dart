import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/update_check.dart';

String releaseJson({
  required String tag,
  List<Map<String, String>> assets = const [],
  String htmlUrl = 'https://github.com/Rafigibran/RanPOS-New/releases/tag/v9',
}) {
  return jsonEncode({'tag_name': tag, 'html_url': htmlUrl, 'assets': assets});
}

void main() {
  group('compareVersions', () {
    test('newer core wins over any build number', () {
      expect(compareVersions('v2.5.1', '2.5.0+99'), greaterThan(0));
      expect(compareVersions('2.4.1+25', 'v2.5.0+26'), lessThan(0));
    });

    test('build number breaks ties on the same core', () {
      expect(compareVersions('v2.5.0+26', '2.5.0+25'), greaterThan(0));
      expect(compareVersions('v2.5.0+25', '2.5.0+26'), lessThan(0));
      expect(compareVersions('v2.5.0', '2.5.0+26'), lessThan(0));
    });

    test('equal tags compare to zero with or without the v', () {
      expect(compareVersions('v2.4.1+25', '2.4.1+25'), 0);
      expect(compareVersions('2.5.0', 'v2.5.0'), 0);
    });
  });

  group('UpdateChecker', () {
    test('newer release with an APK asset uses the asset link', () async {
      final checker = UpdateChecker(
        fetchBody: (_) async => releaseJson(
          tag: 'v2.5.0+26',
          assets: [
            {
              'name': 'ranpos-v2.5.0.apk',
              'browser_download_url': 'https://github.com/x/ranpos-v2.5.0.apk',
            },
          ],
        ),
      );
      final result = await checker.check('2.4.1+25');
      expect(result.status, UpdateStatus.available);
      expect(result.release!.tag, 'v2.5.0+26');
      expect(
        result.release!.downloadUrl,
        'https://github.com/x/ranpos-v2.5.0.apk',
      );
    });

    test('newer release without an APK asset reports no download', () async {
      final checker = UpdateChecker(
        fetchBody: (_) async => releaseJson(tag: 'v2.5.0+26'),
      );
      final result = await checker.check('2.4.1+25');
      expect(result.status, UpdateStatus.noApk);
      expect(result.release, isNull);
    });

    test('non-APK assets do not count as a download', () async {
      final checker = UpdateChecker(
        fetchBody: (_) async => releaseJson(
          tag: 'v2.5.0+26',
          assets: [
            {
              'name': 'notes.txt',
              'browser_download_url': 'https://github.com/x/notes.txt',
            },
          ],
        ),
      );
      final result = await checker.check('2.4.1+25');
      expect(result.status, UpdateStatus.noApk);
      expect(result.release, isNull);
    });

    test('same or older release means up to date', () async {
      final same = UpdateChecker(
        fetchBody: (_) async => releaseJson(tag: 'v2.4.1+25'),
      );
      expect((await same.check('2.4.1+25')).status, UpdateStatus.upToDate);
      final older = UpdateChecker(
        fetchBody: (_) async => releaseJson(tag: 'v2.3.0+23'),
      );
      expect((await older.check('2.4.1+25')).status, UpdateStatus.upToDate);
    });

    test('offline, bad JSON, and missing tag are all unavailable', () async {
      final offline = UpdateChecker(
        fetchBody: (_) async => throw const SocketExceptionClosed(),
      );
      expect(
        (await offline.check('2.4.1+25')).status,
        UpdateStatus.unavailable,
      );
      final badJson = UpdateChecker(fetchBody: (_) async => 'not json{');
      expect(
        (await badJson.check('2.4.1+25')).status,
        UpdateStatus.unavailable,
      );
      final noTag = UpdateChecker(
        fetchBody: (_) async => jsonEncode({'html_url': 'https://x'}),
      );
      expect((await noTag.check('2.4.1+25')).status, UpdateStatus.unavailable);
    });
  });
}

class SocketExceptionClosed implements Exception {
  const SocketExceptionClosed();
  @override
  String toString() => 'SocketException: OS Error: Connection refused';
}
