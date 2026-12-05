import 'store.dart';

/// In-memory [DataStore] for tests. It mimics the local SQLite
/// store: boolean columns are returned as 0/1, inserts get the
/// local owner, and reads return copies so tests cannot mutate
/// stored rows.
class MemoryStore implements DataStore {
  final Map<String, List<Map<String, dynamic>>> _tables = {};
  static const String testOwnerId = 'test-owner';

  List<Map<String, dynamic>> _table(String name) =>
      _tables.putIfAbsent(name, () => []);

  bool _matches(Map<String, dynamic> row, Map<String, Object?> filters) {
    for (final entry in filters.entries) {
      final stored = row[entry.key];
      final wanted = entry.value;
      if (boolColumns.contains(entry.key)) {
        if (intVal(stored) != intVal(wanted)) return false;
      } else if (stored != wanted) {
        return false;
      }
    }
    return true;
  }

  List<Map<String, dynamic>> _sorted(
    List<Map<String, dynamic>> rows,
    String? orderBy,
    bool descending,
  ) {
    if (orderBy == null) return rows;
    final sorted = [...rows];
    sorted.sort((a, b) {
      final av = a[orderBy];
      final bv = b[orderBy];
      final cmp = Comparable.compare(
        av as Comparable? ?? '',
        bv as Comparable? ?? '',
      );
      return descending ? -cmp : cmp;
    });
    return sorted;
  }

  @override
  Future<String?> ownerId() async => testOwnerId;

  @override
  Future<List<Map<String, dynamic>>> list(
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) async {
    var rows = _table(table).where((r) => _matches(r, eq ?? {})).toList();
    rows = _sorted(rows, orderBy, descending);
    if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
    return rows.map((r) => normalizeRow(Map<String, dynamic>.from(r))).toList();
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
    final stored = Map<String, dynamic>.from(denormalizeRow(row));
    stored.putIfAbsent('owner_id', () => testOwnerId);
    _table(table).add(stored);
    return normalizeRow(Map<String, dynamic>.from(stored));
  }

  @override
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  }) async {
    final rows = _table(table);
    final key = row[onConflict];
    final index = rows.indexWhere((r) => r[onConflict] == key);
    final stored = Map<String, dynamic>.from(denormalizeRow(row));
    stored.putIfAbsent('owner_id', () => testOwnerId);
    if (index >= 0) {
      rows[index] = stored;
    } else {
      rows.add(stored);
    }
    return normalizeRow(Map<String, dynamic>.from(stored));
  }

  @override
  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> values,
  ) async {
    final rows = _table(table);
    final index = rows.indexWhere((r) => r['id'] == id);
    if (index < 0) return;
    final merged = Map<String, dynamic>.from(rows[index]);
    for (final entry in denormalizeRow(values).entries) {
      merged[entry.key] = entry.value;
    }
    rows[index] = merged;
  }

  @override
  Future<void> delete(String table, String id) async {
    _table(table).removeWhere((r) => r['id'] == id);
  }

  @override
  Future<void> deleteWhere(String table, String column, Object? value) async {
    _table(table).removeWhere((r) => _matches(r, {column: value}));
  }

  @override
  Future<int> count(String table, {Map<String, Object?>? eq}) async {
    return _table(table).where((r) => _matches(r, eq ?? {})).length;
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> dumpTables(
    List<String> tables,
  ) async {
    final out = <String, List<Map<String, dynamic>>>{};
    for (final table in tables) {
      out[table] = await list(table);
    }
    return out;
  }

  @override
  Future<void> restoreTables(
    Map<String, List<Map<String, dynamic>>> data,
  ) async {
    for (final entry in data.entries) {
      _tables[entry.key] = entry.value
          .map((r) => Map<String, dynamic>.from(denormalizeRow(r)))
          .toList();
    }
  }

  /// Test helper: replace the whole contents of one table.
  void seed(String table, List<Map<String, dynamic>> rows) {
    _tables[table] = rows
        .map((r) => Map<String, dynamic>.from(denormalizeRow(r)))
        .toList();
  }
}
