import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sudoku_master/data/database/local_database.dart';

void main() {
  test(
    'desktop database configuration opens SQLite through FFI',
    () async {
      LocalDatabase.configureForCurrentPlatform();
      expect(databaseFactory, same(databaseFactoryFfi));

      final databases = await Future.wait([
        LocalDatabase.instance.database,
        LocalDatabase.instance.database,
        LocalDatabase.instance.database,
      ]);
      expect(identical(databases[0], databases[1]), isTrue);
      expect(identical(databases[1], databases[2]), isTrue);
      final database = databases.first;
      expect(await database.rawQuery('SELECT 1 AS value'), [
        {'value': 1}
      ]);
    },
    skip: !(Platform.isMacOS || Platform.isWindows || Platform.isLinux),
  );
}
