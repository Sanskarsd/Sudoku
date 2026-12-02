import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_master/features/algorithm_lab/solver_trace.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/sudoku_solver.dart';
import 'package:sudoku_master/features/sudoku/domain/models/sudoku_config.dart';

void main() {
  const puzzle = [
    [0, 0, 3, 0, 2, 0, 6, 0, 0],
    [9, 0, 0, 3, 0, 5, 0, 0, 1],
    [0, 0, 1, 8, 0, 6, 4, 0, 0],
    [0, 0, 8, 1, 0, 2, 9, 0, 0],
    [7, 0, 0, 0, 0, 0, 0, 0, 8],
    [0, 0, 6, 7, 0, 8, 2, 0, 0],
    [0, 0, 2, 6, 0, 9, 5, 0, 0],
    [8, 0, 0, 2, 0, 3, 0, 0, 9],
    [0, 0, 5, 0, 1, 0, 3, 0, 0],
  ];

  for (final algorithm in SolverAlgorithm.values) {
    test('${algorithm.name} solves and records real work', () {
      final run = const TracedSudokuSolver(SudokuConfig.classic)
          .run(puzzle.map(List<int>.of).toList(), algorithm);
      expect(run.metrics.solved, isTrue);
      expect(run.metrics.recursiveCalls, greaterThan(0));
      expect(run.metrics.candidateChecks, greaterThan(0));
      expect(run.events, isNotEmpty);
      expect(
          run.solution.every((row) => row.every((value) => value > 0)), isTrue);
    });
  }

  test('MRV starts with the empty cell having the fewest candidates', () {
    final run = const TracedSudokuSolver(SudokuConfig.classic).run(
        puzzle.map(List<int>.of).toList(), SolverAlgorithm.mrvBacktracking);
    final firstAssignment = run.events
        .firstWhere((event) => event.type == SolverEventType.assignment);
    final solver = const SudokuSolver(SudokuConfig.classic);
    final minimum = [
      for (var row = 0; row < 9; row++)
        for (var column = 0; column < 9; column++)
          if (puzzle[row][column] == 0)
            solver.candidates(puzzle.map(List<int>.of).toList(), row, column)
    ].map((candidates) => candidates.length).reduce((a, b) => a < b ? a : b);

    final chosen = solver.candidates(puzzle.map(List<int>.of).toList(),
        firstAssignment.row, firstAssignment.column);
    expect(chosen.length, minimum);
  });
}
