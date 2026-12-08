import 'package:sqflite/sqflite.dart';
import 'schema.dart';
import 'store.dart';

/// SQLite implementation of [DataStore]. One database file on the
/// phone, shared by every store instance in the process. Boolean
/// columns are stored as 0/1 and converted by [normalizeRow] and
/// [denormalizeRow] so the rest of the app keeps using 0/1 row
/// maps exactly as before.
/// Current schema version. Version 2 added the debts,
/// debt_payments, and reservations tables. Every statement in
/// [localSchemaStatements] uses IF NOT EXISTS, so an upgrade
/// simply re-runs them: tables the phone already has are left
/// alone, missing ones are created, and no row is touched.
const int localSchemaVersion = 2;

/// Runs every schema statement. Used for both fresh installs
/// and upgrades.
Future<void> createLocalSchema(Database db) async {
  for (final statement in localSchemaStatements) {
    await db.execute(statement);
  }
}

class SqliteStore implements DataStore {
  static Database? _shared;
  static Future<Database>? _opening;

  final Future<Database> Function()? _opener;

  /// [opener] is a test seam: tests open an in-memory database
  /// with the same schema instead of the file on the phone.
  SqliteStore({Future<Database> Function()? opener}) : _opener = opener;

  Future<Database> _db() async {
    if (_opener != null) return _opener();
    final open = _opening;
    if (_shared != null) return _shared!;
    if (open != null) return open;
    final future = _openFile();
    _opening = future;
    try {
      _shared = await future;
      return _shared!;
    } finally {
      _opening = null;
    }
  }

  static Future<Database> _openFile() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      '$dir/ranpos.db',
      version: localSchemaVersion,
      onCreate: (db, _) => createLocalSchema(db),
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < localSchemaVersion) {
          await createLocalSchema(db);
        }
      },
    );
  }

  /// Closes the shared database. Only used by tests; the app
  /// keeps its database open for its whole lifetime.
  static Future<void> closeShared() async {
    final db = _shared;
    _shared = null;
    _opening = null;
    await db?.close();
  }

  void _checkTable(String table) {
    if (!backupTables.contains(table)) {
      throw const StoreException('Tabel tidak dikenal.');
    }
  }

  Future<List<Map<String, dynamic>>> _select(
    Database db,
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) async {
    _checkTable(table);
    final where = <String>[];
    final args = <Object?>[];
    for (final entry in (eq ?? {}).entries) {
      if (entry.value == null) {
        where.add('${entry.key} IS NULL');
      } else {
        where.add('${entry.key} = ?');
        args.add(entry.value);
      }
    }
    final sql = StringBuffer('SELECT * FROM $table');
    if (where.isNotEmpty) sql.write(' WHERE ${where.join(' AND ')}');
    if (orderBy != null) {
      sql.write(' ORDER BY $orderBy ${descending ? 'DESC' : 'ASC'}');
    }
    if (limit != null) sql.write(' LIMIT $limit');
    final rows = await db.rawQuery(sql.toString(), args);
    return rows.map((r) => normalizeRow(Map<String, dynamic>.from(r))).toList();
  }

  @override
  Future<String?> ownerId() async => localOwnerId;

  @override
  Future<List<Map<String, dynamic>>> list(
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) {
    return guardStore(() async {
      final db = await _db();
      return _select(
        db,
        table,
        eq: eq,
        orderBy: orderBy,
        descending: descending,
        limit: limit,
      );
    });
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
  }) {
    return list(
      table,
      eq: {column: value},
      orderBy: orderBy,
      descending: descending,
      limit: limit,
    );
  }

  @override
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      final data = denormalizeRow(row);
      data.putIfAbsent('owner_id', () => localOwnerId);
      await db.insert(table, Map<String, Object?>.from(data));
      return normalizeRow(Map<String, dynamic>.from(data));
    });
  }

  @override
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  }) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      final data = denormalizeRow(row);
      data.putIfAbsent('owner_id', () => localOwnerId);
      await db.insert(
        table,
        Map<String, Object?>.from(data),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return normalizeRow(Map<String, dynamic>.from(data));
    });
  }

  @override
  Future<void> update(String table, String id, Map<String, dynamic> values) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      await db.update(
        table,
        Map<String, Object?>.from(denormalizeRow(values)),
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<void> delete(String table, String id) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      await db.delete(table, where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<void> deleteWhere(String table, String column, Object? value) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      if (value == null) {
        await db.delete(table, where: '$column IS NULL');
      } else {
        await db.delete(table, where: '$column = ?', whereArgs: [value]);
      }
    });
  }

  @override
  Future<int> count(String table, {Map<String, Object?>? eq}) {
    return guardStore(() async {
      _checkTable(table);
      final db = await _db();
      final where = <String>[];
      final args = <Object?>[];
      for (final entry in (eq ?? {}).entries) {
        if (entry.value == null) {
          where.add('${entry.key} IS NULL');
        } else {
          where.add('${entry.key} = ?');
          args.add(entry.value);
        }
      }
      final sql = StringBuffer('SELECT COUNT(*) AS n FROM $table');
      if (where.isNotEmpty) sql.write(' WHERE ${where.join(' AND ')}');
      final rows = await db.rawQuery(sql.toString(), args);
      return intVal(rows.isEmpty ? 0 : rows.first['n']);
    });
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> dumpTables(
    List<String> tables,
  ) {
    return guardStore(() async {
      final db = await _db();
      final out = <String, List<Map<String, dynamic>>>{};
      for (final table in tables) {
        out[table] = await _select(db, table);
      }
      return out;
    });
  }

  @override
  Future<void> restoreTables(Map<String, List<Map<String, dynamic>>> data) {
    return guardStore(() async {
      final db = await _db();
      await db.transaction((txn) async {
        for (final entry in data.entries) {
          _checkTable(entry.key);
          await txn.delete(entry.key);
          for (final row in entry.value) {
            final stored = denormalizeRow(row);
            stored.putIfAbsent('owner_id', () => localOwnerId);
            await txn.insert(
              entry.key,
              Map<String, Object?>.from(stored),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      });
    });
  }
}
