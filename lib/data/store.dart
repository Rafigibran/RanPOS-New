import 'dart:async';
import 'package:uuid/uuid.dart';
import 'sqlite_store.dart';

/// The local database is the only store for business data. There
/// is no server, no sync queue, and no account system: every
/// read and write in this file goes to the SQLite database on
/// the phone. A failure part way through a multi-row write
/// leaves the rows already written in place, and the caller
/// reports the failure instead of pretending the whole operation
/// succeeded.

/// The single local owner. The old server schema gave every row
/// an owner_id; the local schema keeps the column so existing
/// code and the backup format stay unchanged, and every row
/// belongs to this one owner.
const String localOwnerId = 'local-owner';

String newId() => const Uuid().v4();

String nowIso() => DateTime.now().toUtc().toIso8601String();

int intVal(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  if (value is bool) return value ? 1 : 0;
  return fallback;
}

bool boolVal(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is int) return value != 0;
  if (value is String) {
    final v = value.toLowerCase();
    if (v == '1' || v == 'true') return true;
    if (v == '0' || v == 'false') return false;
  }
  return fallback;
}

/// Plain-language store failure. The message is safe to show to a
/// shop user as-is; raw database errors are never surfaced.
class StoreException implements Exception {
  final String message;
  const StoreException(this.message);
  @override
  String toString() => message;
}

StoreException _cleanStoreError(Object error) {
  if (error is StoreException) return error;
  return const StoreException('Terjadi kesalahan. Coba lagi nanti.');
}

/// Columns that are booleans in the app's row maps but 0/1
/// integers in SQLite. The store converts both ways so callers
/// never see the difference.
const Set<String> boolColumns = {
  'is_active',
  'stock_tracking',
  'tax_inclusive',
  'is_default',
  'success',
};

Map<String, dynamic> normalizeRow(Map<String, dynamic> row) {
  final out = Map<String, dynamic>.from(row);
  for (final key in boolColumns) {
    if (out.containsKey(key)) out[key] = intVal(out[key]);
  }
  return out;
}

Map<String, dynamic> denormalizeRow(Map<String, dynamic> row) {
  final out = Map<String, dynamic>.from(row);
  for (final key in boolColumns) {
    if (out.containsKey(key)) out[key] = boolVal(out[key]) ? 1 : 0;
  }
  return out;
}

/// Minimal table access used by the whole app. Implementations
/// are [SqliteStore] for the real app and [MemoryStore] for tests.
abstract class DataStore {
  Future<String?> ownerId();
  Future<List<Map<String, dynamic>>> list(
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  });
  Future<Map<String, dynamic>?> byId(String table, String id);
  Future<List<Map<String, dynamic>>> whereEq(
    String table,
    String column,
    Object? value, {
    String? orderBy,
    bool descending = false,
    int? limit,
  });
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row);
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  });
  Future<void> update(String table, String id, Map<String, dynamic> values);
  Future<void> delete(String table, String id);
  Future<void> deleteWhere(String table, String column, Object? value);
  Future<int> count(String table, {Map<String, Object?>? eq});

  /// Read every row of every listed table, for backup export.
  Future<Map<String, List<Map<String, dynamic>>>> dumpTables(
    List<String> tables,
  );

  /// Replace the contents of the given tables with [data] in one
  /// transaction, for backup restore. Tables not present in [data]
  /// are left alone.
  Future<void> restoreTables(Map<String, List<Map<String, dynamic>>> data);
}

DataStore createStore() => SqliteStore();

/// Runs [call] and maps any failure to a plain store error.
Future<T> guardStore<T>(Future<T> Function() call) async {
  try {
    return await call();
  } catch (e) {
    throw _cleanStoreError(e);
  }
}
