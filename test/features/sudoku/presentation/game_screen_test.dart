import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sudoku_master/app/widgets/app_components.dart';
import 'package:sudoku_master/app/theme.dart';
import 'package:sudoku_master/data/database/local_database.dart';
import 'package:sudoku_master/data/migrations/database_migrations.dart';
import 'package:sudoku_master/data/repositories/sudoku_repository.dart';
import 'package:sudoku_master/features/settings/game_settings.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/difficulty_evaluator.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/sudoku_solver.dart';
import 'package:sudoku_master/features/sudoku/domain/models/sudoku_config.dart';
import 'package:sudoku_master/features/sudoku/domain/models/sudoku_puzzle.dart';
import 'package:sudoku_master/features/sudoku/presentation/screens/game_screen.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  for (final config in [
    SudokuConfig.mini,
    SudokuConfig.compact,
    SudokuConfig.classic,
  ]) {
    group('${config.label} entry validation', () {
      testWidgets('accepts a correct rule-valid entry without a mistake',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(config, retainAllClues: false);
        await _pumpGame(tester, h, puzzle);
        final correct = _puzzleSolutionDigit(tester, 0, 0);
        await _enter(tester, 0, 0, correct);
        expect(_cell(tester, 0, 0, correct), findsOneWidget);
        expect(_statusValue('Mistakes', 0), findsOneWidget);
        await _close(tester, h);
      });

      testWidgets('accepts a rule-valid wrong value and increments mistakes',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(config, retainAllClues: false);
        await _pumpGame(tester, h, puzzle);
        final wrong =
            config.digits.firstWhere((digit) => digit != puzzle.solution[0][0]);
        await _enter(tester, 0, 0, wrong);
        expect(_cell(tester, 0, 0, wrong), findsOneWidget);
        expect(_statusValue('Mistakes', 1), findsOneWidget);
        await _close(tester, h);
      });

      testWidgets(
          'can replace a player value after validating without its old value',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(config, retainAllClues: false);
        await _pumpGame(tester, h, puzzle);
        final wrong =
            config.digits.firstWhere((digit) => digit != puzzle.solution[0][0]);
        await _enter(tester, 0, 0, wrong);
        await _enter(tester, 0, 0, puzzle.solution[0][0]);
        expect(_cell(tester, 0, 0, puzzle.solution[0][0]), findsOneWidget);
        expect(_statusValue('Mistakes', 1), findsOneWidget);
        await _close(tester, h);
      });

      testWidgets('rejects a duplicate row entry without changing the cell',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(
          config,
          retainAllClues: false,
          clues: [(0, 1)],
        );
        await _pumpGame(tester, h, puzzle);
        await _enter(tester, 0, 0, puzzle.solution[0][1]);
        expect(find.text('That number already appears in this row.'),
            findsOneWidget);
        expect(_cell(tester, 0, 0), findsNothing);
        expect(_statusValue('Mistakes', 0), findsOneWidget);
        await _close(tester, h);
      });

      testWidgets('rejects a duplicate column entry without changing the cell',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(
          config,
          retainAllClues: false,
          clues: [(1, 0)],
        );
        await _pumpGame(tester, h, puzzle);
        await _enter(tester, 0, 0, puzzle.solution[1][0]);
        expect(find.text('That number already appears in this column.'),
            findsOneWidget);
        expect(_cell(tester, 0, 0), findsNothing);
        await _close(tester, h);
      });
    });

    if (config.hasBoxes) {
      testWidgets('${config.label} rejects a duplicate box entry',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(
          config,
          retainAllClues: false,
          clues: [(1, 1)],
        );
        await _pumpGame(tester, h, puzzle);
        await _enter(tester, 0, 0, puzzle.solution[1][1]);
        expect(find.text('That number already appears in this subgrid.'),
            findsOneWidget);
        expect(_cell(tester, 0, 0), findsNothing);
        await _close(tester, h);
      });
    } else {
      testWidgets('Mini allows equal values in different rows and columns',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(
          config,
          retainAllClues: false,
          clues: [(1, 1)],
        );
        await _pumpGame(tester, h, puzzle);
        final digit = puzzle.solution[1][1];
        await _enter(tester, 0, 0, digit);
        expect(_cell(tester, 0, 0, digit), findsOneWidget);
        expect(_statusValue('Mistakes', 1), findsOneWidget);
        await _close(tester, h);
      });
    }
  }

  group('Hints', () {
    testWidgets('next logical step explains the placement it fills',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.classic, blanks: [(0, 0), (0, 1)]);
      final placement = DifficultyEvaluator(SudokuConfig.classic)
          .evaluate(puzzle.initialBoard)
          .techniques
          .firstWhere((step) =>
              step.placement != null &&
              step.placement!.$1 == 0 &&
              step.placement!.$2 == 0);
      await _pumpGame(tester, h, puzzle);
      await tester.tap(find.byKey(const ValueKey('hint-next')));
      await tester.pumpAndSettle();
      expect(find.text('Logical hint explanation'), findsOneWidget);
      expect(find.text(placement.technique.label), findsOneWidget);
      expect(find.text('Target: R1C1'), findsOneWidget);
      expect(find.text('Reasoning'), findsWidgets);
      await _closeExplanation(tester);
      expect(_cell(tester, 0, 0, puzzle.solution[0][0]), findsOneWidget);
      expect(_statusValue('Hints', 1), findsOneWidget);
      expect(_statusValue('Mistakes', 0), findsOneWidget);
      await _close(tester, h);
    });

    testWidgets('selected-cell hint fills that cell and is undoable',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.classic, blanks: [(0, 0), (0, 1)]);
      await _pumpGame(tester, h, puzzle);
      await _tapCell(tester, 0, 1);
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(_cell(tester, 0, 1, puzzle.solution[0][1]), findsOneWidget);
      expect(find.text('Target: R1C2'), findsOneWidget);
      expect(_statusValue('Hints', 1), findsOneWidget);
      expect(_statusValue('Mistakes', 0), findsOneWidget);
      await _closeExplanation(tester);
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      expect(_cell(tester, 0, 1), findsNothing);
      expect(_statusValue('Hints', 0), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('redo')));
      await tester.pump();
      expect(_cell(tester, 0, 1, puzzle.solution[0][1]), findsOneWidget);
      expect(_statusValue('Hints', 1), findsOneWidget);
      await _close(tester, h);
    });

    testWidgets(
        'selected hint without a direct placement does not fill another cell',
        (tester) async {
      final h = await _harness();
      await _pumpGame(
          tester, h, _puzzle(SudokuConfig.classic, retainAllClues: false));
      await _tapCell(tester, 0, 0);
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(
          find.textContaining(
              'No direct logical placement is currently available'),
          findsOneWidget);
      expect(_cell(tester, 0, 0), findsNothing);
      expect(_cell(tester, 0, 1), findsNothing);
      expect(_statusValue('Hints', 0), findsOneWidget);
      await _close(tester, h);
    });

    testWidgets('solution reveal is separate and explicitly labeled',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.classic, retainAllClues: false);
      await _pumpGame(tester, h, puzzle);
      await tester.tap(find.byKey(const ValueKey('hint-next')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No logical placement is available'),
          findsOneWidget);
      expect(_cell(tester, 0, 0), findsNothing);
      expect(_statusValue('Hints', 0), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('hint-reveal')));
      await tester.pumpAndSettle();
      expect(find.text('Solution reveal explanation'), findsOneWidget);
      expect(find.textContaining('not a logical deduction'), findsOneWidget);
      expect(find.text('Target: R1C1'), findsOneWidget);
      expect(_cell(tester, 0, 0, puzzle.solution[0][0]), findsOneWidget);
      expect(_statusValue('Hints', 1), findsOneWidget);
      expect(_statusValue('Mistakes', 0), findsOneWidget);
      await _closeExplanation(tester);
      await _close(tester, h);
    });

    testWidgets('hint reports missing selection and occupied or fixed cells',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(
        SudokuConfig.classic,
        retainAllClues: false,
        clues: [(0, 1)],
      );
      await _pumpGame(tester, h, puzzle);
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(find.text('Select an empty cell for a cell-specific hint.'),
          findsOneWidget);
      await _tapCell(tester, 0, 1);
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(find.text('That cell is a fixed clue.'), findsOneWidget);
      await _tapCell(tester, 0, 0);
      await tester.tap(find.byKey(ValueKey('digit-${puzzle.solution[0][0]}')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(find.text('That cell already has a value.'), findsOneWidget);
      await _close(tester, h);
    });

    testWidgets('hint completing the board records exactly one win',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.classic, blanks: [(0, 0)]);
      await _pumpGame(tester, h, puzzle);
      await _tapCell(tester, 0, 0);
      await tester.tap(find.byKey(const ValueKey('hint-selected')));
      await tester.pumpAndSettle();
      expect(find.text('Logical hint explanation'), findsOneWidget);
      await _closeExplanation(tester);
      await tester.pumpAndSettle();
      expect(find.text('You won!'), findsOneWidget);
      final stats = await h.repository.statistics();
      expect(stats['games_won'], 1);
      expect(stats['games_lost'], 0);
      expect(await h.db.query('completion_records'), hasLength(1));
      await _close(tester, h);
    });
  });

  group('Undo and redo', () {
    testWidgets('undo restores mistakes and redo restores the same state',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.compact, retainAllClues: false);
      await _pumpGame(tester, h, puzzle);
      final wrong = SudokuConfig.compact.digits
          .firstWhere((digit) => digit != puzzle.solution[0][0]);
      await _enter(tester, 0, 0, wrong);
      expect(_statusValue('Mistakes', 1), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      expect(_cell(tester, 0, 0), findsNothing);
      expect(_statusValue('Mistakes', 0), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('redo')));
      await tester.pump();
      expect(_cell(tester, 0, 0, wrong), findsOneWidget);
      expect(_statusValue('Mistakes', 1), findsOneWidget);
      await _close(tester, h);
    });

    testWidgets('note snapshots restore notes and a new action clears redo',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.compact, retainAllClues: false);
      await _pumpGame(tester, h, puzzle);
      await _tapCell(tester, 0, 0);
      await tester.tap(find.byKey(const ValueKey('note-mode')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('digit-1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('manual-note-0-0-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      expect(find.byKey(const ValueKey('manual-note-0-0-1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('redo')));
      await tester.pump();
      expect(find.byKey(const ValueKey('manual-note-0-0-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('digit-2')));
      await tester.pump();
      final redo =
          tester.widget<IconButton>(find.byKey(const ValueKey('redo')));
      expect(redo.onPressed, isNull);
      await _close(tester, h);
    });

    testWidgets(
        'clear is undoable, fixed clues remain unchanged, and pause blocks controls',
        (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(
        SudokuConfig.classic,
        retainAllClues: false,
        clues: [(0, 1)],
      );
      await _pumpGame(tester, h, puzzle);
      await _tapCell(tester, 0, 0);
      final entered = SudokuConfig.classic.digits
          .firstWhere((digit) => digit != puzzle.solution[0][1]);
      await tester.tap(find.byKey(ValueKey('digit-$entered')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('clear-cell')));
      await tester.pump();
      expect(_cell(tester, 0, 0), findsNothing);
      await tester.tap(find.byKey(const ValueKey('undo')));
      await tester.pump();
      expect(_cell(tester, 0, 0, entered), findsOneWidget);

      await _tapCell(tester, 0, 1);
      final fixedValue = puzzle.solution[0][1];
      final attempted = SudokuConfig.classic.digits
          .firstWhere((digit) => digit != fixedValue);
      await tester.tap(find.byKey(ValueKey('digit-$attempted')));
      await tester.pump();
      expect(_cell(tester, 0, 1, fixedValue), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pause-resume')));
      await tester.pump();
      for (final key in [
        'hint-selected',
        'hint-next',
        'hint-reveal',
      ]) {
        expect(
          tester.widget<AppOutlinedButton>(find.byKey(ValueKey(key))).onPressed,
          isNull,
        );
      }
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('undo')))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('redo')))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('clear-cell')))
              .onPressed,
          isNull);
      await _close(tester, h);
    });

    testWidgets('finished state blocks undo, redo, and clear', (tester) async {
      final h = await _harness();
      final puzzle = _puzzle(SudokuConfig.classic, blanks: [(0, 0)]);
      await _pumpGame(tester, h, puzzle);
      await _enter(tester, 0, 0, puzzle.solution[0][0]);
      await tester.pumpAndSettle();
      expect(find.text('You won!'), findsOneWidget);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('undo')))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('redo')))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('clear-cell')))
              .onPressed,
          isNull);
      await _close(tester, h);
    });
  });

  group('Candidates and manual notes', () {
    for (final config in [
      SudokuConfig.mini,
      SudokuConfig.compact,
      SudokuConfig.classic,
    ]) {
      testWidgets('${config.label} candidates refresh without changing board',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(config, retainAllClues: false);
        await _pumpGame(
          tester,
          h,
          puzzle,
          settings: const GameSettings(
            timerEnabled: false,
            showCandidates: true,
          ),
        );
        expect(
          find.byKey(const ValueKey('calculated-candidate-0-1-1')),
          findsOneWidget,
        );
        expect(_cell(tester, 0, 0), findsNothing,
            reason: 'Displaying candidates must not enter them on the board.');

        final value = puzzle.solution[0][0];
        final outsidePeerGroup =
            config.hasBoxes ? (config.boxRows, config.boxColumns) : (1, 1);
        await _tapCell(tester, 0, 0);
        await tester.tap(find.byKey(ValueKey('digit-$value')));
        await tester.pump();
        expect(_cell(tester, 0, 0, value), findsOneWidget);
        expect(
          find.byKey(ValueKey('calculated-candidate-0-1-$value')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey(
              'calculated-candidate-${outsidePeerGroup.$1}-${outsidePeerGroup.$2}-$value')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('undo')));
        await tester.pump();
        expect(
          find.byKey(ValueKey('calculated-candidate-0-1-$value')),
          findsOneWidget,
        );
        await _close(tester, h);
      });

      testWidgets('${config.label} validates, toggles and preserves notes',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(
          config,
          retainAllClues: false,
          clues: [(0, 1)],
        );
        await _pumpGame(tester, h, puzzle);
        await _tapCell(tester, 0, 0);
        await tester.tap(find.byKey(const ValueKey('note-mode')));
        await tester.pump();

        final invalid = puzzle.solution[0][1];
        await tester.tap(find.byKey(ValueKey('digit-$invalid')));
        await tester.pump();
        expect(
          find.text('That number is not a legal candidate for this cell.'),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('manual-note-0-0-$invalid')),
          findsNothing,
        );

        final valid =
            SudokuSolver(config).candidates(puzzle.initialBoard, 0, 0).first;
        await tester.tap(find.byKey(ValueKey('digit-$valid')));
        await tester.pump();
        expect(find.byKey(ValueKey('manual-note-0-0-$valid')), findsOneWidget);
        await tester.tap(find.byKey(ValueKey('digit-$valid')));
        await tester.pump();
        expect(find.byKey(ValueKey('manual-note-0-0-$valid')), findsNothing);
        await _close(tester, h);
      });

      testWidgets(
          '${config.label} auto-removes peer notes and undo restores them',
          (tester) async {
        final h = await _harness();
        final puzzle = _puzzle(config, retainAllClues: false);
        await _pumpGame(
          tester,
          h,
          puzzle,
          settings: const GameSettings(
            timerEnabled: false,
            automaticNotes: true,
            showCandidates: true,
          ),
        );
        final value = puzzle.solution[0][0];
        final unrelated = config.size - 1;
        await tester.tap(find.byKey(const ValueKey('note-mode')));
        await tester.pump();
        for (final cell in [
          (0, 1),
          (1, 0),
          if (config.hasBoxes) (1, 1),
          (unrelated, unrelated),
        ]) {
          await _tapCell(tester, cell.$1, cell.$2);
          await tester.tap(find.byKey(ValueKey('digit-$value')));
          await tester.pump();
        }
        await tester.tap(find.byKey(const ValueKey('note-mode')));
        await tester.pump();
        await _tapCell(tester, 0, 0);
        await tester.tap(find.byKey(ValueKey('digit-$value')));
        await tester.pump();

        expect(find.byKey(ValueKey('manual-note-0-1-$value')), findsNothing);
        expect(find.byKey(ValueKey('manual-note-1-0-$value')), findsNothing);
        if (config.hasBoxes) {
          expect(find.byKey(ValueKey('manual-note-1-1-$value')), findsNothing);
        }
        expect(
          find.byKey(ValueKey('manual-note-$unrelated-$unrelated-$value')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('undo')));
        await tester.pump();
        expect(find.byKey(ValueKey('manual-note-0-1-$value')), findsOneWidget);
        expect(find.byKey(ValueKey('manual-note-1-0-$value')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('redo')));
        await tester.pump();
        expect(find.byKey(ValueKey('manual-note-0-1-$value')), findsNothing);
        await _close(tester, h);
      });
    }
  });

  testWidgets('mistake-limit game over records a loss, not a daily win',
      (tester) async {
    final h = await _harness();
    final puzzle = _puzzle(SudokuConfig.mini, retainAllClues: false);
    await _pumpGame(
      tester,
      h,
      puzzle,
      dailyDate: '2026-11-30',
      settings: const GameSettings(timerEnabled: false, mistakeLimit: 1),
    );
    final wrong = SudokuConfig.mini.digits
        .firstWhere((digit) => digit != puzzle.solution[0][0]);
    await _enter(tester, 0, 0, wrong);
    await tester.pumpAndSettle();
    expect(find.text('Game over'), findsOneWidget);
    final game = (await h.db.query('games')).single;
    final stats = await h.repository.statistics();
    expect(game['outcome'], 'lost');
    expect(stats['games_played'], 1);
    expect(stats['games_lost'], 1);
    expect(stats['games_won'], 0);
    expect(await h.repository.dailyCompleted('2026-11-30'), isFalse);
    await _close(tester, h);
  });

  testWidgets('restoring a recorded win does not add another result',
      (tester) async {
    final h = await _harness();
    final puzzle = _puzzle(SudokuConfig.mini, blanks: [(0, 0)]);
    final payload = _payload(
      puzzle,
      board: puzzle.solution,
      finished: true,
      outcome: 'won',
    );
    final id = await h.repository.save(payload);
    await h.repository.recordCompletion(
      gameId: id,
      seconds: 12,
      mode: puzzle.config.mode.index,
      difficulty: puzzle.difficulty.index,
      hints: 0,
      mistakes: 0,
      payload: payload,
    );
    await _pumpRestoredGame(tester, h, {...payload, '_gameId': id});
    final stats = await h.repository.statistics();
    expect(stats['games_won'], 1);
    expect(await h.db.query('completion_records'), hasLength(1));
    await _close(tester, h);
  });
}

class _Harness {
  const _Harness(this.db, this.repository);
  final Database db;
  final SudokuRepository repository;
}

Future<_Harness> _harness() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 3,
      onCreate: (database, version) =>
          DatabaseMigrations.createLatest(database),
    ),
  );
  return _Harness(db, SudokuRepository(LocalDatabase.test(db)));
}

SudokuPuzzle _puzzle(
  SudokuConfig config, {
  List<(int, int)> blanks = const [],
  List<(int, int)> clues = const [],
  bool retainAllClues = true,
}) {
  final solver = SudokuSolver(config);
  final solution =
      List.generate(config.size, (_) => List.filled(config.size, 0));
  expect(solver.solve(solution, random: Random(config.size * 17)), isTrue);
  final initial = retainAllClues
      ? solution.map(List<int>.of).toList()
      : List.generate(config.size, (_) => List.filled(config.size, 0));
  if (!retainAllClues) {
    for (final (row, column) in clues) {
      initial[row][column] = solution[row][column];
    }
  }
  for (final (row, column) in blanks) {
    initial[row][column] = 0;
  }
  return SudokuPuzzle(
    config: config,
    solution: solution,
    initialBoard: initial,
    difficulty: SudokuDifficulty.easy,
    seed: 1,
    score: 0,
    hardestTechnique: 'Fixture',
  );
}

int _puzzleSolutionDigit(WidgetTester tester, int row, int column) {
  final game = tester.widget<GameScreen>(find.byType(GameScreen));
  return game.puzzle!.solution[row][column];
}

Map<String, Object?> _payload(
  SudokuPuzzle puzzle, {
  List<List<int>>? board,
  bool finished = false,
  bool gameOver = false,
  String? outcome,
}) =>
    {
      'mode': puzzle.config.mode.index,
      'difficulty': puzzle.difficulty.index,
      'initial': puzzle.initialBoard,
      'solution': puzzle.solution,
      'board': board ?? puzzle.newCurrentBoard(),
      'notes': List.generate(puzzle.config.size,
          (_) => List.generate(puzzle.config.size, (_) => <int>[])),
      'elapsed': 0,
      'mistakes': 0,
      'hints': 0,
      'finished': finished,
      'gameOver': gameOver,
      'outcome': outcome,
      'seed': puzzle.seed,
    };

Future<void> _pumpGame(
  WidgetTester tester,
  _Harness harness,
  SudokuPuzzle puzzle, {
  String? dailyDate,
  GameSettings settings = const GameSettings(timerEnabled: false),
}) async {
  tester.view.physicalSize = const Size(1200, 1400);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(ProviderScope(
    overrides: [gameSettingsProvider.overrideWith((ref) => settings)],
    child: MaterialApp(
      theme: AppTheme.amoled(),
      home: GameScreen(
        puzzle: puzzle,
        dailyDate: dailyDate,
        repository: harness.repository,
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpRestoredGame(
  WidgetTester tester,
  _Harness harness,
  Map<String, Object?> payload,
) async {
  tester.view.physicalSize = const Size(1200, 1400);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      gameSettingsProvider
          .overrideWith((ref) => const GameSettings(timerEnabled: false)),
    ],
    child: MaterialApp(
      theme: AppTheme.amoled(),
      home: GameScreen.restore({...payload, '_gameId': payload['_gameId']},
          repository: harness.repository),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _tapCell(WidgetTester tester, int row, int column) async {
  await tester.tap(find.byKey(ValueKey('cell-$row-$column')));
  await tester.pump();
}

Future<void> _enter(WidgetTester tester, int row, int column, int digit) async {
  await _tapCell(tester, row, column);
  await tester.tap(find.byKey(ValueKey('digit-$digit')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Finder _cell(WidgetTester tester, int row, int column, [Object? text]) =>
    find.descendant(
      of: find.byKey(ValueKey('cell-$row-$column')),
      matching: find.text(text?.toString() ?? ''),
    );

Finder _statusValue(String label, int value) => find.descendant(
      of: find
          .ancestor(
            of: find.text(label),
            matching: find.byType(Row),
          )
          .first,
      matching: find.text('$value'),
    );

Future<void> _close(WidgetTester tester, _Harness harness) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await harness.db.close();
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

Future<void> _closeExplanation(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Close explanation'));
  await tester.pumpAndSettle();
}
