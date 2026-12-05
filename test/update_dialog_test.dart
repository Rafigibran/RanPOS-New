import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/apk_download.dart';
import 'package:ranpos/data/apk_install.dart';
import 'package:ranpos/data/update_check.dart';
import 'package:ranpos/ui/update_dialog.dart';
import 'package:ranpos/ui/update_download_dialog.dart';

class FakeDownloader extends ApkDownloader {
  FakeDownloader({this.failTimes = 0, this.total = 100, this.gate});

  int failTimes;
  int total;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<File> download({
    required Uri url,
    required File destination,
    DownloadProgress? onProgress,
  }) async {
    calls++;
    if (calls <= failTimes) {
      throw const HttpException('gagal');
    }
    onProgress?.call(total ~/ 2, total);
    if (gate != null) await gate!.future;
    onProgress?.call(total, total);
    // No real file write here: widget tests run in a fake async
    // zone where real file IO never completes. Byte-level
    // download correctness is covered by apk_download_test.
    return destination;
  }
}

class FakeInstaller extends ApkInstaller {
  FakeInstaller({this.fail = false});

  bool fail;
  String? installedPath;

  @override
  Future<void> install(String apkPath) async {
    if (fail) {
      throw const ApkInstallException('Tidak bisa membuka installer.');
    }
    installedPath = apkPath;
  }
}

const _release = ReleaseInfo(
  tag: 'v2.6.0',
  downloadUrl: 'https://example.invalid/ranpos.apk',
);

Future<void> _pumpOpener(
  WidgetTester tester,
  Future<void> Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('Buka'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
}

void main() {
  group('update dialog', () {
    testWidgets('Download returns true, Nanti returns false', (tester) async {
      bool? result;
      await _pumpOpener(tester, (context) async {
        result = await showUpdateDialog(
          context,
          release: _release,
          currentVersion: '2.5.0+26',
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('Pembaruan tersedia'), findsOneWidget);
      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('Nanti closes without downloading', (tester) async {
      bool? result;
      await _pumpOpener(tester, (context) async {
        result = await showUpdateDialog(
          context,
          release: _release,
          currentVersion: '2.5.0+26',
        );
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });

  group('download dialog', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ranpos_dlg');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    File destination() => File('${temp.path}/ranpos-update.apk');

    testWidgets('shows progress, then Install opens the installer', (
      tester,
    ) async {
      final downloader = FakeDownloader();
      final installer = FakeInstaller();
      final gate = Completer<void>();
      downloader.gate = gate;
      await _pumpOpener(
        tester,
        (context) => showUpdateDownloadDialog(
          context,
          release: _release,
          downloader: downloader,
          installer: installer,
          destination: destination(),
        ),
      );
      await tester.pump();
      expect(find.text('Mengunduh pembaruan'), findsOneWidget);
      expect(find.textContaining('50%'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Pembaruan siap dipasang'), findsOneWidget);
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(installer.installedPath, destination().path);
      expect(find.text('Pembaruan siap dipasang'), findsNothing);
    });

    testWidgets('a failed download can be retried', (tester) async {
      final downloader = FakeDownloader(failTimes: 1);
      await _pumpOpener(
        tester,
        (context) => showUpdateDownloadDialog(
          context,
          release: _release,
          downloader: downloader,
          installer: FakeInstaller(),
          destination: destination(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Download gagal'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(downloader.calls, 2);
      expect(find.text('Pembaruan siap dipasang'), findsOneWidget);
    });

    testWidgets('a failed install stays in the dialog with a message', (
      tester,
    ) async {
      await _pumpOpener(
        tester,
        (context) => showUpdateDownloadDialog(
          context,
          release: _release,
          downloader: FakeDownloader(),
          installer: FakeInstaller(fail: true),
          destination: destination(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak bisa membuka installer.'), findsOneWidget);
      expect(find.text('Pembaruan siap dipasang'), findsOneWidget);
    });
  });
}
