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
}
