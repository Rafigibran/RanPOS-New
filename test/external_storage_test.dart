import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/external_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('without the platform channel there is no shared access', () async {
    const access = ExternalStorageAccess();
    expect(await access.canWriteSharedStorage(), isFalse);
    expect(await access.sharedStorageRoot(), isNull);
    await access.openManageStorageSettings();
  });

  test('resolveAccessibleFolder uses the shared root when granted', () async {
    final root = await Directory.systemTemp.createTemp('ranpos-shared-');
    try {
      final access = _FakeAccess(granted: true, root: root.path);
      final dir = await resolveAccessibleFolder(
        'RanPOS/Export',
        access: access,
      );
      expect(dir.path, '${root.path}/RanPOS/Export');
      expect(await dir.exists(), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('resolveAccessibleFolder fails plainly without any folder', () async {
    const access = ExternalStorageAccess();
    await expectLater(
      resolveAccessibleFolder('RanPOS/Export', access: access),
      throwsA(isA<AccessibleFolderException>()),
    );
  });
}

class _FakeAccess extends ExternalStorageAccess {
  _FakeAccess({required this.granted, this.root});

  final bool granted;
  final String? root;

  @override
  Future<bool> canWriteSharedStorage() async => granted;

  @override
  Future<String?> sharedStorageRoot() async => root;
}
