import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'external_storage.dart';
import 'schema.dart';
import 'store.dart';

/// Plain-language backup failure. The message is safe to show to
/// a shop user as-is.
class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

/// Copies `*.json` backup files from [from] into [to],
/// skipping names already present at the destination. Used once
/// when backups move from the hidden app-specific folder to
/// shared storage. Never deletes the sources.
Future<void> migrateBackups({
  required Directory from,
  required Directory to,
}) async {
  await to.create(recursive: true);
  final entries = await from.list().toList();
  for (final entry in entries) {
    if (entry is! File) continue;
    final name = entry.uri.pathSegments.last;
    if (!name.endsWith('.json')) continue;
    final destination = File('${to.path}/$name');
    if (await destination.exists()) continue;
    await entry.copy(destination.path);
  }
}

/// Backup of the whole local database as one JSON file in the
/// RanPOS folder. The file holds every table from [backupTables]
/// plus the export time, so a restore can rebuild the database
/// exactly. Automatic backups run at most once every 24 hours,
/// checked at startup and whenever the app comes back to the
/// foreground; the manual button in Settings writes a backup
/// immediately and never deletes manual files.
class BackupService {
  final DataStore _store;
  final Future<Directory> Function()? _directoryProvider;
  final SharedPreferences? _prefsOverride;
  final ExternalStorageAccess _storageAccess;

  BackupService({
    DataStore? store,
    Future<Directory> Function()? directoryProvider,
    SharedPreferences? prefs,
    ExternalStorageAccess? storageAccess,
  }) : _store = store ?? createStore(),
       _directoryProvider = directoryProvider,
       _prefsOverride = prefs,
       _storageAccess = storageAccess ?? const ExternalStorageAccess();

  /// Preference key holding the last automatic or manual backup
  /// time as an ISO-8601 string.
  static const String lastBackupKey = 'ranpos_last_backup';

  /// Folder name inside external storage (or the documents
  /// folder when external storage is unavailable).
  static const String backupFolderName = 'RanPOS';

  static const Duration autoBackupInterval = Duration(hours: 24);

  /// Automatic backups kept on the phone. Manual backups are
  /// never pruned.
  static const int keepAutoBackups = 7;

  Future<SharedPreferences> _prefs() async =>
      _prefsOverride ?? await SharedPreferences.getInstance();

  /// The RanPOS folder, created when it does not exist yet.
  ///
  /// The folder lives on shared storage (`/storage/emulated/0/RanPOS`)
  /// when the app may write there, so the owner can open it from
  /// any file manager. Without that access it falls back to the
  /// app-specific folder, which Android hides from file managers.
  /// An explicit [directoryProvider] always wins; it is the test
  /// seam and keeps existing callers unchanged.
  Future<Directory> backupDirectory() async {
    if (_directoryProvider != null) return _directoryProvider();
    try {
      if (await _storageAccess.canWriteSharedStorage()) {
        final root = await _storageAccess.sharedStorageRoot();
        if (root != null && root.isNotEmpty) {
          final dir = Directory('$root/$backupFolderName');
          await dir.create(recursive: true);
          await _migrateFromLegacy(dir);
          return dir;
        }
      }
    } catch (_) {
      // Fall through to the app-specific folder below.
    }
    try {
      final base = await _legacyBase();
      final dir = Directory('${base.path}/$backupFolderName');
      await dir.create(recursive: true);
      return dir;
    } catch (_) {
      throw const BackupException('Tidak bisa membuka folder backup.');
    }
  }

  Future<Directory> _legacyBase() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {
      base = null;
    }
    base ??= await getApplicationDocumentsDirectory();
    return base;
  }

  /// Copies backup files left in the hidden app-specific folder
  /// into the shared folder, skipping names already present.
  /// Best effort only: the old copies stay where they are.
  Future<void> _migrateFromLegacy(Directory target) async {
    try {
      final legacy = Directory(
        '${(await _legacyBase()).path}/$backupFolderName',
      );
      if (legacy.path == target.path) return;
      if (!await legacy.exists()) return;
      await migrateBackups(from: legacy, to: target);
    } catch (_) {}
  }

  Future<DateTime?> lastBackupAt() async {
    try {
      final raw = (await _prefs()).getString(lastBackupKey);
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  /// Writes an automatic backup when the last backup is at least
  /// 24 hours old (or there is none). Returns true when a backup
  /// was written. Never throws: a failed check only skips this
  /// run, and the next launch tries again.
  Future<bool> maybeAutoBackup() async {
    try {
      final last = await lastBackupAt();
      if (last != null &&
          DateTime.now().difference(last) < autoBackupInterval) {
        return false;
      }
      await runBackup();
      return true;
    } catch (_) {
      return false;
    }
  }

  String _stamp(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.year}${two(at.month)}${two(at.day)}-'
        '${two(at.hour)}${two(at.minute)}${two(at.second)}';
  }

  /// Writes a backup file now and records the time. Manual
  /// backups get a `manual` marker in the file name so pruning
  /// never deletes them.
  Future<File> runBackup({bool manual = false, DateTime? now}) async {
    final at = now ?? DateTime.now();
    final dir = await backupDirectory();
    final name = manual
        ? 'ranpos-backup-manual-${_stamp(at)}.json'
        : 'ranpos-backup-${_stamp(at)}.json';
    final file = File('${dir.path}/$name');
    final data = await _store.dumpTables(backupTables);
    final payload = {'version': 2, 'exportedAt': nowIso(), 'tables': data};
    await file.writeAsString(jsonEncode(payload));
    try {
      await (await _prefs()).setString(
        lastBackupKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {}
    if (!manual) await _pruneAutoBackups(dir);
    return file;
  }

  Future<void> _pruneAutoBackups(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where((e) => e is File)
          .cast<File>()
          .toList();
      final auto =
          files
              .where(
                (f) =>
                    f.path.endsWith('.json') &&
                    f.uri.pathSegments.last.startsWith('ranpos-backup-') &&
                    !f.uri.pathSegments.last.contains('manual'),
              )
              .toList()
            ..sort((a, b) => b.path.compareTo(a.path));
      for (final extra in auto.skip(keepAutoBackups)) {
        try {
          await extra.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Replaces the whole database with the contents of a backup
  /// file. Unknown tables in the file (for example the old plan
  /// tables) are ignored; a file that is not a RanPOS backup is
  /// rejected before anything is written.
  Future<void> restoreFromBytes(Uint8List bytes) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const BackupException('Berkas backup tidak bisa dibaca.');
    }
    if (decoded is! Map || decoded['version'] != 2) {
      throw const BackupException('Berkas ini bukan backup RanPOS.');
    }
    final tables = decoded['tables'];
    if (tables is! Map) {
      throw const BackupException('Berkas backup tidak berisi data.');
    }
    final data = <String, List<Map<String, dynamic>>>{};
    for (final entry in tables.entries) {
      final name = entry.key.toString();
      if (!backupTables.contains(name)) continue;
      final rows = entry.value;
      if (rows is! List) {
        throw BackupException('Berkas backup rusak di tabel $name.');
      }
      final parsed = <Map<String, dynamic>>[];
      for (final row in rows) {
        if (row is! Map) {
          throw BackupException('Berkas backup rusak di tabel $name.');
        }
        parsed.add(Map<String, dynamic>.from(row));
      }
      data[name] = parsed;
    }
    if (data.isEmpty) {
      throw const BackupException('Berkas backup tidak berisi data.');
    }
    await _store.restoreTables(data);
    try {
      await (await _prefs()).setString(
        lastBackupKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {}
  }

  Future<void> restoreFromFile(File file) async {
    await restoreFromBytes(await file.readAsBytes());
  }
}
