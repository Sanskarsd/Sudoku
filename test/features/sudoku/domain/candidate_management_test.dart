import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/sudoku_solver.dart';
import 'package:sudoku_master/features/sudoku/domain/models/sudoku_config.dart';

void main() {
  for (final config in [
    SudokuConfig.mini,
    SudokuConfig.compact,
    SudokuConfig.classic,
  ]) {
    group('${config.label} candidates', () {
      test('exclude values already used in the row and column', () {
        final board = _empty(config.size)
          ..[0][1] = 1
          ..[1][0] = 2;

        final candidates = SudokuSolver(config).candidates(board, 0, 0);

        expect(candidates, isNot(contains(1)));
        expect(candidates, isNot(contains(2)));
        expect(candidates, containsAll(config.digits.where((n) => n > 2)));
      });

      test('occupied and out-of-range cells have no candidates', () {
        final board = _empty(config.size)..[0][0] = 1;
        final solver = SudokuSolver(config);

        expect(solver.candidates(board, 0, 0), isEmpty);
        expect(solver.candidates(board, -1, 0), isEmpty);
        expect(solver.candidates(board, 0, config.size), isEmpty);
        expect(solver.candidates(_empty(config.size - 1), 0, 0), isEmpty);
      });

      test('returns no candidates when row and column rule out all values', () {
        final board = _empty(config.size);
        for (var column = 1; column < config.size; column++) {
          board[0][column] = column + 1;
        }
        board[1][0] = 1;

        expect(SudokuSolver(config).candidates(board, 0, 0), isEmpty);
        expect(board[0][0], 0, reason: 'Candidate calculation is read-only.');
      });

      test('candidates recalculate after placement and clearing', () {
        final board = _empty(config.size);
        final solver = SudokuSolver(config);
        expect(solver.candidates(board, 0, 0), config.digits);

        board[0][1] = 1;
        expect(solver.candidates(board, 0, 0), isNot(contains(1)));

        board[0][1] = 0;
        expect(solver.candidates(board, 0, 0), config.digits);
      });

      test('an empty cell starts with every configured digit', () {
        expect(
          SudokuSolver(config).candidates(_empty(config.size), 0, 0).toSet(),
          config.digits.toSet(),
        );
      });
    });
  }

  for (final config in [SudokuConfig.compact, SudokuConfig.classic]) {
    test('${config.label} also excludes values used in its subgrid', () {
      final board = _empty(config.size)..[1][1] = 1;
      final candidates = SudokuSolver(config).candidates(board, 0, 0);
      expect(candidates, isNot(contains(1)));
    });
  }

  test('Mini does not apply a box constraint', () {
    final board = _empty(SudokuConfig.mini.size)..[1][1] = 1;
    expect(
        SudokuSolver(SudokuConfig.mini).candidates(board, 0, 0), contains(1));
  });
}

List<List<int>> _empty(int size) =>
    List.generate(size, (_) => List.filled(size, 0));
