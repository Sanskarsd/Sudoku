import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../migrations/database_migrations.dart';

class LocalDatabase {
  LocalDatabase._();
  LocalDatabase.test(Database database) : _db = database;
  static final instance = LocalDatabase._();
  Database? _db;
  Future<Database>? _opening;

  static void configureForCurrentPlatform() {
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }

  Future<Database> get database {
    final opened = _db;
    if (opened != null) return Future.value(opened);
    return _opening ??= _openDatabase();
  }

  Future<Database> _openDatabase() async {
    try {
      final database = await openDatabase(
        p.join(await getDatabasesPath(), 'sudoku_master.db'),
        version: 3,
        onCreate: (db, version) => DatabaseMigrations.createLatest(db),
        onUpgrade: DatabaseMigrations.migrate,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      );
      _db = database;
      return database;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }
}
