import 'dart:math';

import '../models/sudoku_config.dart';
import '../models/sudoku_puzzle.dart';
import 'difficulty_evaluator.dart';
import 'sudoku_solver.dart';

class PuzzleGenerationException implements Exception {
  const PuzzleGenerationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SudokuGenerator {
  const SudokuGenerator({
    this.maxAttempts = 8,
    this.maxRemovals = 81,
    this.thresholds = const DifficultyThresholds(),
  });
  final int maxAttempts;
  final int maxRemovals;
  final DifficultyThresholds thresholds;

  SudokuPuzzle generatePuzzle(
    SudokuConfig config,
    SudokuDifficulty requestedDifficulty, {
    int? randomSeed,
  }) {
    final seed = randomSeed ?? Random.secure().nextInt(0x7fffffff);
    final random = Random(seed);
    final solver = SudokuSolver(config);
    final evaluator = DifficultyEvaluator(config, thresholds: thresholds);
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final solutionBoard = List.generate(
        config.size,
        (_) => List.filled(config.size, 0),
      );
      if (!solver.solve(solutionBoard, random: random)) continue;
      final solution = solutionBoard.map(List<int>.of).toList();
      final initial = solution.map(List<int>.of).toList();
      final cells = <(int, int)>[];
      for (var r = 0; r < config.size; r++) {
        for (var c = 0; c < config.size; c++) {
          cells.add((r, c));
        }
      }
      if (requestedDifficulty == SudokuDifficulty.easy) {
        cells
          ..clear()
          ..addAll(_easyRemovalOrder(config, random));
      } else {
        cells.shuffle(random);
      }
      final clueFloor = _minimumClues(config, requestedDifficulty);
      var removed = 0;
      var clueCount = config.size * config.size;
      for (final (r, c) in cells) {
        if (clueCount <= clueFloor || removed >= maxRemovals) break;
        final saved = initial[r][c];
        initial[r][c] = 0;
        if (solver.countSolutions(initial, limit: 2) == 1) {
          removed++;
          clueCount--;
          final result = evaluator.evaluate(initial);
          if (_matches(config, requestedDifficulty, result) &&
              _meetsEasyRequirements(config, requestedDifficulty, initial,
                  removed)) {
            if (_verify(config, solver, initial, solution)) {
              return SudokuPuzzle(
                config: config,
                solution: solution,
                initialBoard: initial,
                difficulty: requestedDifficulty,
                seed: seed ^ attempt,
                score: result.score,
                hardestTechnique: result.hardestTechnique,
              );
            }
          }
        } else {
          initial[r][c] = saved;
        }
      }
      // Test the bounded candidate at its final clue level as well.
      final result = evaluator.evaluate(initial);
      if (_matches(config, requestedDifficulty, result) &&
          _meetsEasyRequirements(
              config, requestedDifficulty, initial, removed) &&
          _verify(config, solver, initial, solution)) {
        return SudokuPuzzle(
          config: config,
          solution: solution,
          initialBoard: initial,
          difficulty: requestedDifficulty,
          seed: seed ^ attempt,
          score: result.score,
          hardestTechnique: result.hardestTechnique,
        );
      }
    }
    throw PuzzleGenerationException(
      'Could not generate a verified ${requestedDifficulty.name} ${config.label} in $maxAttempts attempts. Try again or choose another difficulty.',
    );
  }

  int _minimumClues(SudokuConfig config, SudokuDifficulty difficulty) {
    final total = config.size * config.size;
    if (difficulty == SudokuDifficulty.easy) {
      return total - _maximumEasyBlanks(config);
    }
    if (config.mode == SudokuMode.mini) return 6;
    final fraction = switch (difficulty) {
      SudokuDifficulty.easy => .58,
      SudokuDifficulty.medium => .40,
      SudokuDifficulty.hard => .30,
      SudokuDifficulty.expert => .22,
    };
    final theoreticalFloor =
        config.mode == SudokuMode.classic ? 17 : config.size;
    return max(theoreticalFloor, (total * fraction).round());
  }

  int _maximumEasyBlanks(SudokuConfig config) {
    // Mini difficulty is intentionally not classified by score or technique.
    if (config.mode == SudokuMode.mini) return config.size;
    // Easy puzzles are classified below the evaluator's Medium score floor.
    // Every required single placement costs at least one point.
    final cells = config.size * config.size;
    return max(0, (cells * thresholds.mediumScoreFraction).ceil() - 1);
  }

  int _minimumEasyBlanks(SudokuConfig config) => switch (config.mode) {
        SudokuMode.mini => config.size,
        SudokuMode.compact => 8,
        SudokuMode.classic => 20,
      };

  bool _meetsEasyRequirements(
    SudokuConfig config,
    SudokuDifficulty difficulty,
    List<List<int>> board,
    int removed,
  ) {
    if (difficulty != SudokuDifficulty.easy) return true;
    if (removed < _minimumEasyBlanks(config) ||
        !_hasRequiredBlankCoverage(config, board)) {
      return false;
    }
    return true;
  }

  bool _hasRequiredBlankCoverage(SudokuConfig config, List<List<int>> board) {
    if (config.mode == SudokuMode.mini) {
      for (var i = 0; i < config.size; i++) {
        if (!board[i].contains(0) ||
            !List.generate(config.size, (r) => board[r][i]).contains(0)) {
          return false;
        }
      }
      return true;
    }
    for (var row = 0; row < config.size; row += config.boxRows) {
      for (var column = 0; column < config.size; column += config.boxColumns) {
        var hasBlank = false;
        for (var r = row; r < row + config.boxRows; r++) {
          for (var c = column; c < column + config.boxColumns; c++) {
            if (board[r][c] == 0) hasBlank = true;
          }
        }
        if (!hasBlank) return false;
      }
    }
    return true;
  }

  List<(int, int)> _easyRemovalOrder(SudokuConfig config, Random random) {
    final required = <(int, int)>[];
    if (config.mode == SudokuMode.mini) {
      final columns = List<int>.generate(config.size, (i) => i)
        ..shuffle(random);
      for (var row = 0; row < config.size; row++) {
        required.add((row, columns[row]));
      }
    } else {
      for (var row = 0; row < config.size; row += config.boxRows) {
        for (var column = 0;
            column < config.size;
            column += config.boxColumns) {
          required.add((
            row + random.nextInt(config.boxRows),
            column + random.nextInt(config.boxColumns),
          ));
        }
      }
    }
    required.shuffle(random);
    final remaining = <(int, int)>[];
    for (var row = 0; row < config.size; row++) {
      for (var column = 0; column < config.size; column++) {
        if (!required.contains((row, column))) remaining.add((row, column));
      }
    }
    remaining.shuffle(random);
    return [...required, ...remaining];
  }

  bool _matches(
    SudokuConfig config,
    SudokuDifficulty requested,
    DifficultyResult result,
  ) {
    if (config.mode == SudokuMode.mini) {
      return result.solved && requested == SudokuDifficulty.easy;
    }
    return result.solved && result.classification == requested;
  }

  bool _verify(
    SudokuConfig config,
    SudokuSolver solver,
    List<List<int>> initial,
    List<List<int>> solution,
  ) {
    if (initial.length != config.size ||
        initial.any((r) => r.length != config.size) ||
        !solver.isValid(initial) ||
        !solver.isValid(solution) ||
        solution.any((r) => r.contains(0)) ||
        solver.countSolutions(initial, limit: 2) != 1) {
      return false;
    }
    for (var r = 0; r < config.size; r++) {
      for (var c = 0; c < config.size; c++) {
        if (initial[r][c] != 0 && initial[r][c] != solution[r][c]) return false;
      }
    }
    return true;
  }
}
