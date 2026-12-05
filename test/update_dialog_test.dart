import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/update_check.dart';
import 'package:ranpos/ui/update_dialog.dart';

void main() {
  testWidgets('update dialog offers the release and downloads it', (
    tester,
  ) async {
    String? downloaded;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showUpdateDialog(
                context,
                release: const ReleaseInfo(
                  tag: 'v2.5.0+26',
                  downloadUrl: 'https://example.invalid/ranpos.apk',
                ),
                currentVersion: '2.4.1+25',
                onDownload: (url) async {
                  downloaded = url;
                },
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Pembaruan tersedia'), findsOneWidget);
    expect(
      find.textContaining('RanPOS v2.5.0+26 sudah tersedia'),
      findsOneWidget,
    );
    expect(find.textContaining('2.4.1+25'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(downloaded, 'https://example.invalid/ranpos.apk');
    expect(find.text('Pembaruan tersedia'), findsNothing);
  });

  testWidgets('Nanti closes the dialog without downloading', (tester) async {
    var downloaded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showUpdateDialog(
                context,
                release: const ReleaseInfo(
                  tag: 'v2.5.0+26',
                  downloadUrl: 'https://example.invalid/ranpos.apk',
                ),
                currentVersion: '2.4.1+25',
                onDownload: (_) async {
                  downloaded = true;
                },
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nanti'));
    await tester.pumpAndSettle();
    expect(downloaded, isFalse);
    expect(find.text('Pembaruan tersedia'), findsNothing);
  });
}
