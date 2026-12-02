import 'dart:convert';
import 'package:sqflite/sqflite.dart';

import '../database/local_database.dart';

class SudokuRepository {
  SudokuRepository(this.database);
  final LocalDatabase database;

  Future<void> clearSavedGames() async {
    final db = await database.database;
    await db.delete('games', where: 'completed = 0 AND outcome IS NULL');
  }

  Future<void> resetProgress() async {
    final db = await database.database;
    await db.transaction((txn) async {
      await txn.delete('completion_records');
      await txn.delete('games');
      await txn.delete('daily_challenges');
      await txn.update(
        'stats',
        {
          'games_started': 0,
          'games_played': 0,
          'games_won': 0,
          'games_lost': 0,
          'best_seconds': null,
          'total_seconds': 0,
          'hints_used': 0,
          'mistakes_made': 0,
          'current_streak': 0,
          'longest_streak': 0,
          'last_completion_date': null,
        },
        where: 'id = 1',
      );
    });
  }

  Future<int> save(Map<String, Object?> game, {int? id}) async {
    final db = await database.database;
    final now = DateTime.now().toIso8601String();
    final dailyDate = game['dailyDate'] as String?;
    final row = {
      'saved_at': now,
      'payload': jsonEncode(game),
      'daily_date': dailyDate,
    };
    if (id != null) {
      final updated = await db.update('games', row,
          where: 'id = ? AND completed = 0 AND outcome IS NULL',
          whereArgs: [id]);
      if (updated == 0) {
        throw StateError(
            'Game $id no longer exists or already has an outcome.');
      }
      return id;
    }
    return db.transaction((txn) async {
      if (dailyDate != null) {
        final existing = await txn.query(
          'games',
          columns: ['id'],
          where: 'daily_date = ? AND completed = 0 AND outcome IS NULL',
          whereArgs: [dailyDate],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          throw StateError(
              'An active daily challenge already exists for $dailyDate.');
        }
      }
      final newId = await txn.insert('games', {
        ...row,
        'completed': 0,
        'outcome': null,
      });
      await txn.rawUpdate(
          'UPDATE stats SET games_started = games_started + 1 WHERE id = 1');
      if (dailyDate != null) {
        await txn.insert(
          'daily_challenges',
          {
            'challenge_date': dailyDate,
            'mode': game['mode'],
            'difficulty': game['difficulty'],
            'seed': game['seed'] ?? 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      return newId;
    });
  }

  Future<List<Map<String, Object?>>> savedGames() async =>
      (await (await database.database).query(
        'games',
        where: 'completed = 0 AND outcome IS NULL',
        orderBy: 'saved_at DESC',
      ))
          .cast<Map<String, Object?>>();

  Future<Map<String, Object?>?> activeDailyGame(String dateKey) async {
    final rows = await (await database.database).query(
      'games',
      columns: ['id', 'payload'],
      where: 'daily_date = ? AND completed = 0 AND outcome IS NULL',
      whereArgs: [dateKey],
      orderBy: 'saved_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final payload =
        jsonDecode(rows.single['payload']! as String) as Map<String, Object?>;
    return {...payload, '_gameId': rows.single['id']};
  }

  Future<Map<String, Object?>?> latest() async {
    final rows = await savedGames();
    if (rows.isEmpty) return null;
    final payload =
        jsonDecode(rows.first['payload']! as String) as Map<String, Object?>;
    return {...payload, '_gameId': rows.first['id']};
  }

  Future<bool> recordCompletion({
    required int gameId,
    required int seconds,
    required int mode,
    required int difficulty,
    required int hints,
    required int mistakes,
    String? dailyDate,
    required Map<String, Object?> payload,
  }) async {
    final db = await database.database;
    return db.transaction<bool>((txn) async {
      final claimed = await txn.update(
        'games',
        {
          'saved_at': DateTime.now().toIso8601String(),
          'payload': jsonEncode(payload),
          'completed': 1,
          'daily_date': dailyDate,
          'outcome': 'won',
        },
        where: 'id = ? AND completed = 0 AND outcome IS NULL',
        whereArgs: [gameId],
      );
      if (claimed == 0) return false;
      await txn.insert(
        'completion_records',
        {
          'game_id': gameId,
          'completed_at': DateTime.now().toIso8601String(),
          'seconds': seconds,
          'mode': mode,
          'difficulty': difficulty,
          'hints': hints,
          'mistakes': mistakes,
          'daily_date': dailyDate,
        },
      );
      final rows = await txn.query('stats', where: 'id = 1', limit: 1);
      final stats = rows.single;
      final now = DateTime.now();
      final today = _dateKey(now);
      final yesterday = _dateKey(now.subtract(const Duration(days: 1)));
      final lastDate = stats['last_completion_date'] as String?;
      final current = stats['current_streak']! as int;
      final newStreak = lastDate == today
          ? current
          : lastDate == yesterday
              ? current + 1
              : 1;
      final previousBest = stats['best_seconds'] as int?;
      await txn.update(
          'stats',
          {
            'games_played': (stats['games_played']! as int) + 1,
            'games_won': (stats['games_won']! as int) + 1,
            'best_seconds': previousBest == null || seconds < previousBest
                ? seconds
                : previousBest,
            'total_seconds': (stats['total_seconds']! as int) + seconds,
            'hints_used': (stats['hints_used']! as int) + hints,
            'mistakes_made': (stats['mistakes_made']! as int) + mistakes,
            'current_streak': newStreak,
            'longest_streak': newStreak > (stats['longest_streak']! as int)
                ? newStreak
                : stats['longest_streak'],
            'last_completion_date': today,
          },
          where: 'id = 1');
      if (dailyDate != null) {
        await txn.update(
            'daily_challenges', {'completed': 1, 'completed_game_id': gameId},
            where: 'challenge_date = ?', whereArgs: [dailyDate]);
      }
      return true;
    });
  }

  Future<bool> recordLoss({
    required int gameId,
    required int seconds,
    required int hints,
    required int mistakes,
    String? dailyDate,
    required Map<String, Object?> payload,
  }) async {
    final db = await database.database;
    return db.transaction<bool>((txn) async {
      final claimed = await txn.update(
        'games',
        {
          'saved_at': DateTime.now().toIso8601String(),
          'payload': jsonEncode(payload),
          'completed': 1,
          'daily_date': dailyDate,
          'outcome': 'lost',
        },
        where: 'id = ? AND completed = 0 AND outcome IS NULL',
        whereArgs: [gameId],
      );
      if (claimed == 0) return false;
      await txn.rawUpdate('''
        UPDATE stats
        SET games_played = games_played + 1,
            games_lost = games_lost + 1,
            total_seconds = total_seconds + ?,
            hints_used = hints_used + ?,
            mistakes_made = mistakes_made + ?
        WHERE id = 1
      ''', [seconds, hints, mistakes]);
      return true;
    });
  }

  Future<bool> recordAbandonment({
    required int gameId,
    required int seconds,
    required int hints,
    required int mistakes,
    String? dailyDate,
    required Map<String, Object?> payload,
  }) async {
    final db = await database.database;
    return db.transaction<bool>((txn) async {
      final claimed = await txn.update(
        'games',
        {
          'saved_at': DateTime.now().toIso8601String(),
          'payload': jsonEncode(payload),
          'completed': 1,
          'daily_date': dailyDate,
          'outcome': 'abandoned',
        },
        where: 'id = ? AND completed = 0 AND outcome IS NULL',
        whereArgs: [gameId],
      );
      if (claimed == 0) return false;
      await txn.rawUpdate('''
        UPDATE stats
        SET games_played = games_played + 1,
            total_seconds = total_seconds + ?,
            hints_used = hints_used + ?,
            mistakes_made = mistakes_made + ?
        WHERE id = 1
      ''', [seconds, hints, mistakes]);
      return true;
    });
  }

  Future<String?> gameOutcome(int gameId) async {
    final rows = await (await database.database).query(
      'games',
      columns: ['outcome'],
      where: 'id = ?',
      whereArgs: [gameId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.single['outcome'] as String?;
  }

  Future<Map<String, Object?>> statistics() async {
    final db = await database.database;
    final rows = await db.query('stats', where: 'id = 1', limit: 1);
    return rows.single;
  }

  /// Builds progression metrics from terminal game rows and persisted win
  /// records. The aggregate stats row is used only for the historical
  /// `games_started` counter; unfinished sessions are excluded.
  Future<Map<String, Object?>> progressSnapshot() async {
    final db = await database.database;
    final statsRows = await db.query('stats', where: 'id = 1', limit: 1);
    final started = statsRows.isEmpty
        ? 0
        : (statsRows.single['games_started'] as int? ?? 0);
    final games = await db.query(
      'games',
      columns: ['outcome', 'payload', 'daily_date'],
      where: 'completed = 1 AND outcome IN (?, ?, ?)',
      whereArgs: ['won', 'lost', 'abandoned'],
    );

    var won = 0;
    var lost = 0;
    var abandoned = 0;
    var hints = 0;
    var mistakes = 0;
    final byMode = List.generate(3, (index) => _emptyBreakdown(index));
    final byDifficulty = List.generate(4, (index) => _emptyBreakdown(index));
    final completedDailyDates = <String>{};

    void countOutcome(Map<String, Object?> breakdown, String outcome) {
      breakdown['played'] = (breakdown['played']! as int) + 1;
      breakdown[outcome] = (breakdown[outcome]! as int) + 1;
    }

    for (final game in games) {
      final outcome = game['outcome']! as String;
      switch (outcome) {
        case 'won':
          won++;
          break;
        case 'lost':
          lost++;
          break;
        case 'abandoned':
          abandoned++;
          break;
      }
      final payload =
          jsonDecode(game['payload']! as String) as Map<String, Object?>;
      final hintCount = payload['hints'];
      final mistakeCount = payload['mistakes'];
      if (hintCount is num) hints += hintCount.toInt();
      if (mistakeCount is num) mistakes += mistakeCount.toInt();

      final mode = payload['mode'];
      final difficulty = payload['difficulty'];
      if (mode is int && mode >= 0 && mode < byMode.length) {
        countOutcome(byMode[mode], outcome);
      }
      if (difficulty is int &&
          difficulty >= 0 &&
          difficulty < byDifficulty.length) {
        countOutcome(byDifficulty[difficulty], outcome);
      }
      final dailyDate = game['daily_date'] as String?;
      if (outcome == 'won' && dailyDate != null) {
        completedDailyDates.add(dailyDate);
      }
    }

    // Include persisted challenge completions even if an older game record
    // did not retain its daily_date column.
    final dailyRows = await db.query(
      'daily_challenges',
      columns: ['challenge_date'],
      where: 'completed = 1',
    );
    completedDailyDates
        .addAll(dailyRows.map((row) => row['challenge_date']! as String));

    final wins = await db.query(
      'completion_records',
      columns: [
        'seconds',
        'mode',
        'difficulty',
        'hints',
        'mistakes',
        'daily_date',
        'completed_at',
      ],
      orderBy: 'completed_at DESC',
    );
    final times = wins.map((row) => row['seconds']! as int).toList();
    final totalPlayed = won + lost + abandoned;
    final rateDenominator = won + lost;
    final streaks = _dailyStreaks(completedDailyDates, DateTime.now());

    return {
      'overall': <String, Object?>{
        'games_started': started,
        'games_played': totalPlayed,
        'games_won': won,
        'games_lost': lost,
        'games_abandoned': abandoned,
        'win_rate': rateDenominator == 0 ? 0.0 : won / rateDenominator,
        'average_seconds': times.isEmpty
            ? null
            : times.reduce((a, b) => a + b) ~/ times.length,
        'best_seconds':
            times.isEmpty ? null : times.reduce((a, b) => a < b ? a : b),
        'hints_used': hints,
        'mistakes_made': mistakes,
        'current_streak': streaks.$1,
        'longest_streak': streaks.$2,
      },
      'by_mode': byMode,
      'by_difficulty': byDifficulty,
      'daily_dates': completedDailyDates.toList()
        ..sort((a, b) => b.compareTo(a)),
      'recent_wins': wins,
    };
  }

  Map<String, Object?> _emptyBreakdown(int category) => {
        'category': category,
        'played': 0,
        'won': 0,
        'lost': 0,
        'abandoned': 0,
      };

  (int, int) _dailyStreaks(Set<String> keys, DateTime today) {
    final completed = <DateTime>{};
    for (final key in keys) {
      final parts = key.split('-');
      if (parts.length != 3) continue;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final day = int.tryParse(parts[2]);
      if (year == null || month == null || day == null) continue;
      final date = DateTime.utc(year, month, day);
      if (date.year == year && date.month == month && date.day == day) {
        completed.add(date);
      }
    }
    if (completed.isEmpty) return (0, 0);

    final ordered = completed.toList()..sort();
    var longest = 1;
    var run = 1;
    for (var index = 1; index < ordered.length; index++) {
      final gap = ordered[index].difference(ordered[index - 1]).inDays;
      run = gap == 1 ? run + 1 : 1;
      if (run > longest) longest = run;
    }

    var cursor = DateTime.utc(today.year, today.month, today.day);
    if (!completed.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var current = 0;
    while (completed.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return (current, longest);
  }

  Future<List<Map<String, Object?>>> completionBreakdown(
      {String? groupBy}) async {
    final db = await database.database;
    final column = switch (groupBy) {
      'mode' => 'mode',
      'difficulty' => 'difficulty',
      'month' => "strftime('%Y-%m', completed_at)",
      _ => null,
    };
    if (column == null) {
      return db.query('completion_records', orderBy: 'completed_at DESC');
    }
    return db.rawQuery(
        'SELECT $column AS category, COUNT(*) AS games, AVG(seconds) AS average_seconds FROM completion_records GROUP BY category ORDER BY category');
  }

  Future<bool> dailyCompleted(String dateKey) async {
    final db = await database.database;
    final rows = await db.query('daily_challenges',
        columns: ['completed'],
        where: 'challenge_date = ?',
        whereArgs: [dateKey],
        limit: 1);
    if (rows.isNotEmpty && rows.single['completed'] == 1) return true;
    final historicalWins = await db.query(
      'games',
      columns: ['id'],
      where: 'daily_date = ? AND completed = 1 AND outcome = ?',
      whereArgs: [dateKey, 'won'],
      limit: 1,
    );
    return historicalWins.isNotEmpty;
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
