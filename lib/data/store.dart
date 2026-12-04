import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/env_config.dart';
import 'supabase_config.dart';

/// Supabase is the only store for business data. There is no local
/// database and no sync queue: every read and write in this file
/// goes through the Supabase client that was configured at build
/// time. When the build has no configuration, or the service
/// cannot be reached, writes fail with a plain message and nothing
/// is saved anywhere else. Sequential writes are used because
/// PostgREST has no multi-table transaction from the client; a
/// failure part way through a multi-row write leaves the rows
/// already written in place, and the caller reports the failure
/// instead of pretending the whole operation succeeded.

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
/// shop user as-is; raw service errors are never surfaced.
class StoreException implements Exception {
  final String message;
  const StoreException(this.message);
  @override
  String toString() => message;
}

StoreException _cleanStoreError(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('connection') ||
      text.contains('timed out') ||
      text.contains('network is unreachable') ||
      text.contains('connection refused')) {
    return const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }
  if (text.contains('row-level') ||
      text.contains('permission denied') ||
      text.contains('42501') ||
      text.contains('jwt')) {
    return const StoreException(
      'Kamu tidak punya izin untuk data ini. Hubungi pemilik usaha.',
    );
  }
  if (error is StoreException) return error;
  return const StoreException('Terjadi kesalahan. Coba lagi nanti.');
}

/// Columns that are booleans in Supabase but 0/1 integers in the
/// row maps the rest of the app has always used. The store converts
/// both ways so callers never see the difference.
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
    if (out.containsKey(key)) out[key] = boolVal(out[key]);
  }
  return out;
}

/// Minimal table access used by the whole app. Implementations are
/// [SupabaseStore] for the real app and [MemoryStore] for tests.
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
}

DataStore createStore() => SupabaseStore();

class SupabaseStore implements DataStore {
  SupabaseClient get _client {
    final client = SupabaseConfig.client;
    if (!supabaseConfigured || client == null) {
      throw const StoreException(
        'Data belum siap. Minta pemilik menyelesaikan penyiapan, lalu coba lagi.',
      );
    }
    return client;
  }

  @override
  Future<String?> ownerId() async {
    if (!supabaseConfigured) return null;
    return SupabaseConfig.client?.auth.currentUser?.id;
  }

  Future<List<dynamic>> _run(Future<dynamic> Function() call) async {
    try {
      final result = await call();
      if (result is List) return result;
      if (result is Map) return [result];
      return const [];
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> list(
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) async {
    final client = _client;
    final uid = await ownerId();
    final filters = <String, Object?>{...?eq};
    if (uid != null) filters.putIfAbsent('owner_id', () => uid);
    dynamic query = client.from(table).select();
    for (final entry in filters.entries) {
      if (entry.value == null) {
        query = query.isFilter(entry.key, null);
      } else {
        query = query.eq(entry.key, entry.value);
      }
    }
    if (orderBy != null) {
      query = query.order(orderBy, ascending: !descending);
    }
    if (limit != null) query = query.limit(limit);
    final rows = await _run(() => query);
    return rows
        .map((r) => normalizeRow(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> byId(String table, String id) async {
    final rows = await list(table, eq: {'id': id}, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<List<Map<String, dynamic>>> whereEq(
    String table,
    String column,
    Object? value, {
    String? orderBy,
    bool descending = false,
    int? limit,
  }) async {
    return list(
      table,
      eq: {column: value},
      orderBy: orderBy,
      descending: descending,
      limit: limit,
    );
  }

  @override
  Future<Map<String, dynamic>> insert(
    String table,
    Map<String, dynamic> row,
  ) async {
    final client = _client;
    final uid = await ownerId();
    final data = denormalizeRow(row);
    if (uid != null) data.putIfAbsent('owner_id', () => uid);
    try {
      final result = await client.from(table).insert(data).select().single();
      return normalizeRow(Map<String, dynamic>.from(result));
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  }) async {
    final client = _client;
    final uid = await ownerId();
    final data = denormalizeRow(row);
    if (uid != null) data.putIfAbsent('owner_id', () => uid);
    try {
      final result = await client
          .from(table)
          .upsert(data, onConflict: onConflict)
          .select()
          .single();
      return normalizeRow(Map<String, dynamic>.from(result));
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> values,
  ) async {
    final client = _client;
    try {
      await client.from(table).update(denormalizeRow(values)).eq('id', id);
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<void> delete(String table, String id) async {
    final client = _client;
    try {
      await client.from(table).delete().eq('id', id);
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<void> deleteWhere(String table, String column, Object? value) async {
    final client = _client;
    try {
      if (value == null) {
        await client.from(table).delete().isFilter(column, null);
      } else {
        await client.from(table).delete().eq(column, value);
      }
    } catch (e) {
      throw _cleanStoreError(e);
    }
  }

  @override
  Future<int> count(String table, {Map<String, Object?>? eq}) async {
    final rows = await list(table, eq: eq);
    return rows.length;
  }
}
