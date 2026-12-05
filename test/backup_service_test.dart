import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/backup_service.dart';
import 'package:ranpos/data/external_storage.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/schema.dart';
import 'package:ranpos/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeStorageAccess extends ExternalStorageAccess {
  FakeStorageAccess({required this.granted, this.root});

  final bool granted;
  final String? root;

  @override
  Future<bool> canWriteSharedStorage() async => granted;

  @override
  Future<String?> sharedStorageRoot() async => root;
}

/// Backup export, restore, the 24 hour rule, and pruning, against
/// a memory store and a temporary folder. Nothing touches the
/// real database or the real RanPOS folder.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late MemoryStore store;
  late BackupService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('ranpos-backup-test-');
    store = MemoryStore();
    service = BackupService(
      store: store,
      directoryProvider: () async => dir,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> seed() async {
    await store.insert('products', {'id': 'p1', 'name': 'Kopi'});
    await store.insert('staff_users', {
      'id': 'u1',
      'name': 'Pemilik',
      'role': 'owner',
    });
  }

  test('runBackup writes one JSON file with every table', () async {
    await seed();
    final file = await service.runBackup(now: DateTime(2026, 12, 5, 20, 30, 0));
    expect(file.path, endsWith('ranpos-backup-20261205-203000.json'));
    expect(await file.exists(), isTrue);
    final decoded = jsonDecode(await file.readAsString()) as Map;
    expect(decoded['version'], 2);
    final tables = decoded['tables'] as Map;
    expect((tables['products'] as List).length, 1);
    expect((tables['staff_users'] as List).length, 1);
    expect(tables.keys.length, backupTables.length);
    expect(await service.lastBackupAt(), isNotNull);
  });

  test('restore rebuilds the database from the backup file', () async {
    await seed();
    final file = await service.runBackup();
    final fresh = MemoryStore();
    final restore = BackupService(
      store: fresh,
      directoryProvider: () async => dir,
      prefs: await SharedPreferences.getInstance(),
    );
    await restore.restoreFromFile(file);
    expect((await fresh.byId('products', 'p1'))?['name'], 'Kopi');
    expect((await fresh.byId('staff_users', 'u1'))?['role'], 'owner');
  });

  test('restore ignores unknown tables and rejects bad files', () async {
    final good = {
      'version': 2,
      'exportedAt': nowIso(),
      'tables': {
        'products': [
          {'id': 'p1', 'name': 'Kopi'},
        ],
        'subscriptions': [
          {'id': 'x', 'plan': 'business'},
        ],
      },
    };
    await service.restoreFromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(good))),
    );
    expect((await store.byId('products', 'p1'))?['name'], 'Kopi');

    await expectLater(
      service.restoreFromBytes(Uint8List.fromList(utf8.encode('bukan json'))),
      throwsA(isA<BackupException>()),
    );
    await expectLater(
      service.restoreFromBytes(
        Uint8List.fromList(
          utf8.encode(jsonEncode({'version': 3, 'tables': {}})),
        ),
      ),
      throwsA(isA<BackupException>()),
    );
    await expectLater(
      service.restoreFromBytes(
        Uint8List.fromList(
          utf8.encode(jsonEncode({'version': 1, 'tables': {}})),
        ),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('maybeAutoBackup runs once, then waits 24 hours', () async {
    expect(await service.maybeAutoBackup(), isTrue);
    expect(await service.maybeAutoBackup(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      BackupService.lastBackupKey,
      DateTime.now().subtract(const Duration(hours: 25)).toIso8601String(),
    );
    expect(await service.maybeAutoBackup(), isTrue);
  });

  test('automatic backups prune to seven, manual backups stay', () async {
    for (var i = 0; i < 9; i++) {
      await service.runBackup(now: DateTime(2026, 12, 5, 20, 0, i));
    }
    final manual = await service.runBackup(
      manual: true,
      now: DateTime(2026, 12, 5, 21, 0, 0),
    );
    for (var i = 10; i < 12; i++) {
      await service.runBackup(now: DateTime(2026, 12, 5, 20, 0, i));
    }
    final files = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .toList();
    final auto = files.where((n) => !n.contains('manual')).toList();
    expect(auto.length, BackupService.keepAutoBackups);
    expect(files, contains(manual.uri.pathSegments.last));
  });

  test('lastBackupAt is null before any backup', () async {
    expect(await service.lastBackupAt(), isNull);
  });

  test('shared storage root is used when access is granted', () async {
    final root = await Directory.systemTemp.createTemp('ranpos-shared-');
    try {
      final granted = BackupService(
        store: store,
        storageAccess: FakeStorageAccess(granted: true, root: root.path),
        prefs: await SharedPreferences.getInstance(),
      );
      final dir = await granted.backupDirectory();
      expect(dir.path, '${root.path}/RanPOS');
      await seed();
      final file = await granted.runBackup();
      expect(file.path, startsWith('${root.path}/RanPOS/'));
      expect(await file.exists(), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('without shared access the folder cannot open in tests', () async {
    final denied = BackupService(
      store: store,
      storageAccess: FakeStorageAccess(granted: false),
      prefs: await SharedPreferences.getInstance(),
    );
    await expectLater(
      denied.backupDirectory(),
      throwsA(isA<BackupException>()),
    );
  });

  test(
    'migrateBackups copies missing JSON files and keeps existing ones',
    () async {
      final from = await Directory.systemTemp.createTemp('ranpos-mig-from-');
      final to = await Directory.systemTemp.createTemp('ranpos-mig-to-');
      try {
        await File('${from.path}/a.json').writeAsString('{"a":1}');
        await File('${from.path}/b.json').writeAsString('{"b":2}');
        await File('${from.path}/notes.txt').writeAsString('hi');
        await File('${to.path}/b.json').writeAsString('keep');
        await migrateBackups(from: from, to: to);
        expect(await File('${to.path}/a.json').readAsString(), '{"a":1}');
        expect(await File('${to.path}/b.json').readAsString(), 'keep');
        expect(await File('${to.path}/notes.txt').exists(), isFalse);
      } finally {
        await from.delete(recursive: true);
        await to.delete(recursive: true);
      }
    },
  );
}
