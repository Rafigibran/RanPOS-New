import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';
import 'package:ranpos/data/apk_install.dart';

void main() {
  test('installer maps plugin results to plain messages', () async {
    final ok = ApkInstaller(
      openFile: (_, __) async => OpenResult(type: ResultType.done),
    );
    await ok.install('/tmp/x.apk');

    final denied = ApkInstaller(
      openFile: (_, __) async =>
          OpenResult(type: ResultType.permissionDenied, message: 'denied'),
    );
    await expectLater(
      denied.install('/tmp/x.apk'),
      throwsA(
        isA<ApkInstallException>().having(
          (e) => e.message,
          'message',
          contains('Izin install'),
        ),
      ),
    );

    final throwing = ApkInstaller(
      openFile: (_, __) async => throw Exception('boom'),
    );
    await expectLater(
      throwing.install('/tmp/x.apk'),
      throwsA(isA<ApkInstallException>()),
    );
  });
}
