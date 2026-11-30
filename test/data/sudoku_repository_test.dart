import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sudoku_master/data/database/local_database.dart';
import 'package:sudoku_master/data/migrations/database_migrations.dart';
import 'package:sudoku_master/data/repositories/sudoku_repository.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('v1 database migrates while preserving existing game totals', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
        'CREATE TABLE games(id INTEGER PRIMARY KEY, saved_at TEXT NOT NULL, payload TEXT NOT NULL, completed INTEGER NOT NULL DEFAULT 0)');
    await db.execute(
        'CREATE TABLE stats(id INTEGER PRIMARY KEY, games_played INTEGER NOT NULL DEFAULT 0, games_won INTEGER NOT NULL DEFAULT 0, best_seconds INTEGER)');
    await db.insert('stats',
        {'id': 1, 'games_played': 4, 'games_won': 3, 'best_seconds': 89});

    await DatabaseMigrations.migrate(db, 1, 3);
    final stats = (await db.query('stats')).single;
    final columns = (await db.rawQuery('PRAGMA table_info(games)'))
        .map((row) => row['name'])
        .toSet();
    expect(stats['games_started'], 4);
    expect(stats['games_won'], 3);
    expect(stats['games_lost'], 0);
    expect(stats['best_seconds'], 89);
    expect(columns.contains('daily_date'), isTrue);
    expect(columns.contains('outcome'), isTrue);
    expect(
        await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='completion_records'"),
        hasLength(1));
    await db.close();
  });

  test('save restores game payload and completion is recorded once', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (database, version) =>
            DatabaseMigrations.createLatest(database),
      ),
    );
    final repository = SudokuRepository(LocalDatabase.test(db));
    final payload = <String, Object?>{
      'mode': 2,
      'difficulty': 0,
      'initial': [
        [1, 0],
        [0, 1]
      ],
      'board': [
        [1, 2],
        [2, 1]
      ],
      'solution': [
        [1, 2],
        [2, 1]
      ],
      'notes': [
        [1, 3],
        [],
        [2]
      ],
      'elapsed': 32,
      'mistakes': 1,
      'hints': 0,
      'finished': true,
      'dailyDate': '2026-11-30',
    };
    final id = await repository.save(payload);
    final restored = await repository.latest();
    expect(restored?['board'], payload['board']);
    expect(restored?['notes'], payload['notes']);
    expect(restored?['_gameId'], id);

    for (var i = 0; i < 2; i++) {
      await repository.recordCompletion(
        gameId: id,
        seconds: 32,
        mode: 2,
        difficulty: 0,
        hints: 0,
        mistakes: 1,
        dailyDate: '2026-11-30',
        payload: payload,
      );
    }
    final stats = await repository.statistics();
    expect(stats['games_started'], 1);
    expect(stats['games_won'], 1);
    expect(stats['total_seconds'], 32);
    expect(stats['mistakes_made'], 1);
    final game =
        (await db.query('games', where: 'id = ?', whereArgs: [id])).single;
    expect(game['outcome'], 'won');
    expect(await repository.dailyCompleted('2026-11-30'), isTrue);
    expect(await repository.savedGames(), isEmpty);
    await db.close();
  });

  test(
      'loss outcome is recorded once and does not complete its daily challenge',
      () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (database, version) =>
            DatabaseMigrations.createLatest(database),
      ),
    );
    final repository = SudokuRepository(LocalDatabase.test(db));
    final payload = <String, Object?>{
      'mode': 1,
      'difficulty': 0,
      'board': <List<int>>[],
      'dailyDate': '2026-11-30',
      'gameOver': true,
      'finished': true,
    };
    final id = await repository.save(payload);
    for (var i = 0; i < 2; i++) {
      await repository.recordLoss(
        gameId: id,
        seconds: 20,
        hints: 1,
        mistakes: 3,
        dailyDate: '2026-11-30',
        payload: {...payload, 'outcome': 'lost'},
      );
    }

    final game =
        (await db.query('games', where: 'id = ?', whereArgs: [id])).single;
    final stats = await repository.statistics();
    expect(game['completed'], 1);
    expect(game['outcome'], 'lost');
    expect(stats['games_played'], 1);
    expect(stats['games_lost'], 1);
    expect(stats['games_won'], 0);
    expect(stats['total_seconds'], 20);
    expect(await repository.dailyCompleted('2026-11-30'), isFalse);
    expect(await repository.completionBreakdown(), isEmpty);
    await db.close();
  });

  test('v2 outcomes backfill wins and explicit losses without losing totals',
      () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''CREATE TABLE games(
      id INTEGER PRIMARY KEY,
      saved_at TEXT NOT NULL,
      payload TEXT NOT NULL,
      completed INTEGER NOT NULL DEFAULT 0,
      daily_date TEXT
    )''');
    await db.execute('''CREATE TABLE stats(
      id INTEGER PRIMARY KEY,
      games_started INTEGER NOT NULL DEFAULT 0,
      games_played INTEGER NOT NULL DEFAULT 0,
      games_won INTEGER NOT NULL DEFAULT 0,
      best_seconds INTEGER,
      total_seconds INTEGER NOT NULL DEFAULT 0,
      hints_used INTEGER NOT NULL DEFAULT 0,
      mistakes_made INTEGER NOT NULL DEFAULT 0,
      current_streak INTEGER NOT NULL DEFAULT 0,
      longest_streak INTEGER NOT NULL DEFAULT 0,
      last_completion_date TEXT
    )''');
    await db.insert('stats', {
      'id': 1,
      'games_started': 1,
      'games_played': 1,
      'games_won': 1,
      'best_seconds': 40,
      'total_seconds': 40,
    });
    await db.execute('''CREATE TABLE completion_records(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      game_id INTEGER NOT NULL UNIQUE,
      completed_at TEXT NOT NULL,
      seconds INTEGER NOT NULL,
      mode INTEGER NOT NULL,
      difficulty INTEGER NOT NULL,
      hints INTEGER NOT NULL,
      mistakes INTEGER NOT NULL,
      daily_date TEXT
    )''');
    await db.execute('''CREATE TABLE daily_challenges(
      challenge_date TEXT PRIMARY KEY,
      mode INTEGER NOT NULL,
      difficulty INTEGER NOT NULL,
      seed INTEGER NOT NULL,
      completed INTEGER NOT NULL DEFAULT 0,
      completed_game_id INTEGER
    )''');
    await db.insert('games', {
      'id': 4,
      'saved_at': '2026-11-30T10:00:00',
      'payload': '{}',
      'completed': 1,
    });
    await db.insert('games', {
      'id': 5,
      'saved_at': '2026-11-30T11:00:00',
      'payload': '{"gameOver":true,"elapsed":9,"hints":2,"mistakes":3}',
      'completed': 1,
    });
    await db.insert('completion_records', {
      'game_id': 4,
      'completed_at': '2026-11-30T10:00:00',
      'seconds': 40,
      'mode': 1,
      'difficulty': 0,
      'hints': 0,
      'mistakes': 0,
    });

    await DatabaseMigrations.migrate(db, 2, 3);
    final games = await db.query('games', orderBy: 'id');
    final game = games.first;
    final stats = (await db.query('stats')).single;
    expect(game['outcome'], 'won');
    expect(games[1]['outcome'], 'lost');
    expect(stats['games_played'], 2);
    expect(stats['games_lost'], 1);
    expect(stats['total_seconds'], 49);
    expect(stats['hints_used'], 2);
    expect(stats['mistakes_made'], 3);
    expect(stats['games_won'], 1);
    expect(stats['best_seconds'], 40);
    await db.close();
  });
}
