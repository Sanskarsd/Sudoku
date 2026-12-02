import '../sudoku/domain/models/sudoku_config.dart';
import '../sudoku/domain/engine/sudoku_solver.dart';

enum SolverAlgorithm {
  basicBacktracking,
  mrvBacktracking,
  bitmaskBacktracking,
  dlx,
}

enum SolverEventType { candidate, assignment, rejection, backtrack, solved }

class SolverEvent {
  const SolverEvent(this.type, this.row, this.column, this.value);

  final SolverEventType type;
  final int row;
  final int column;
  final int value;
}

class SolverMetrics {
  const SolverMetrics({
    required this.recursiveCalls,
    required this.candidateChecks,
    required this.assignments,
    required this.backtracks,
    required this.maxDepth,
    required this.duration,
    required this.solved,
  });

  final int recursiveCalls;
  final int candidateChecks;
  final int assignments;
  final int backtracks;
  final int maxDepth;
  final Duration duration;
  final bool solved;
}

class SolverRun {
  const SolverRun(
      {required this.solution, required this.events, required this.metrics});

  final List<List<int>> solution;
  final List<SolverEvent> events;
  final SolverMetrics metrics;
}

class _ExactCoverRow {
  const _ExactCoverRow(this.row, this.column, this.value, this.columns);

  final int row;
  final int column;
  final int value;
  final Set<String> columns;
}

/// Synchronous, deterministic solvers used by Algorithm Lab and benchmarks.
/// The UI can replay [events] without mutating the original puzzle.
class TracedSudokuSolver {
  const TracedSudokuSolver(this.config);

  final SudokuConfig config;

  SolverRun run(
    List<List<int>> puzzle,
    SolverAlgorithm algorithm, {
    int maxEvents = 100000,
  }) {
    if (algorithm == SolverAlgorithm.dlx) {
      return _runDlx(puzzle, maxEvents: maxEvents);
    }
    final board = puzzle.map(List<int>.of).toList();
    final events = <SolverEvent>[];
    var recursiveCalls = 0;
    var candidateChecks = 0;
    var assignments = 0;
    var backtracks = 0;
    var maxDepth = 0;
    final stopwatch = Stopwatch()..start();

    void emit(SolverEvent event) {
      if (events.length < maxEvents) events.add(event);
    }

    List<int> regularCandidates(int row, int column) {
      final result = <int>[];
      for (final value in config.digits) {
        candidateChecks++;
        emit(SolverEvent(SolverEventType.candidate, row, column, value));
        if (SudokuSolver(config).isAllowed(board, row, column, value)) {
          result.add(value);
        }
      }
      return result;
    }

    List<int> bitmaskCandidates(int row, int column) {
      var used = 0;
      for (var i = 0; i < config.size; i++) {
        used |= 1 << board[row][i];
        used |= 1 << board[i][column];
      }
      if (config.hasBoxes) {
        final rowStart = row ~/ config.boxRows * config.boxRows;
        final columnStart = column ~/ config.boxColumns * config.boxColumns;
        for (var r = rowStart; r < rowStart + config.boxRows; r++) {
          for (var c = columnStart; c < columnStart + config.boxColumns; c++) {
            used |= 1 << board[r][c];
          }
        }
      }
      final result = <int>[];
      for (final value in config.digits) {
        candidateChecks++;
        emit(SolverEvent(SolverEventType.candidate, row, column, value));
        if ((used & (1 << value)) == 0) result.add(value);
      }
      return result;
    }

    List<int> candidates(int row, int column) =>
        algorithm == SolverAlgorithm.bitmaskBacktracking
            ? bitmaskCandidates(row, column)
            : regularCandidates(row, column);

    (int, int, List<int>)? chooseCell() {
      (int, int, List<int>)? selected;
      for (var row = 0; row < config.size; row++) {
        for (var column = 0; column < config.size; column++) {
          if (board[row][column] != 0) continue;
          final options = candidates(row, column);
          if (options.isEmpty) return (row, column, options);
          if (algorithm == SolverAlgorithm.basicBacktracking ||
              algorithm == SolverAlgorithm.bitmaskBacktracking) {
            return (row, column, options);
          }
          if (selected == null || options.length < selected.$3.length) {
            selected = (row, column, options);
          }
        }
      }
      return selected;
    }

    bool search(int depth) {
      recursiveCalls++;
      if (depth > maxDepth) maxDepth = depth;
      final cell = chooseCell();
      if (cell == null) {
        emit(const SolverEvent(SolverEventType.solved, -1, -1, 0));
        return true;
      }
      final (row, column, options) = cell;
      for (final value in options) {
        board[row][column] = value;
        assignments++;
        emit(SolverEvent(SolverEventType.assignment, row, column, value));
        if (search(depth + 1)) return true;
        board[row][column] = 0;
        backtracks++;
        emit(SolverEvent(SolverEventType.backtrack, row, column, value));
        emit(SolverEvent(SolverEventType.rejection, row, column, value));
      }
      return false;
    }

    final solved = SudokuSolver(config).isValid(board) && search(0);
    stopwatch.stop();
    return SolverRun(
      solution: board,
      events: List.unmodifiable(events),
      metrics: SolverMetrics(
        recursiveCalls: recursiveCalls,
        candidateChecks: candidateChecks,
        assignments: assignments,
        backtracks: backtracks,
        maxDepth: maxDepth,
        duration: stopwatch.elapsed,
        solved: solved,
      ),
    );
  }

  SolverRun _runDlx(List<List<int>> puzzle, {required int maxEvents}) {
    final board = puzzle.map(List<int>.of).toList();
    final events = <SolverEvent>[];
    var recursiveCalls = 0;
    var candidateChecks = 0;
    var assignments = 0;
    var backtracks = 0;
    var maxDepth = 0;
    final stopwatch = Stopwatch()..start();

    void emit(SolverEvent event) {
      if (events.length < maxEvents) events.add(event);
    }

    final validator = SudokuSolver(config);
    if (!validator.isValid(board)) {
      stopwatch.stop();
      return SolverRun(
        solution: board,
        events: const [],
        metrics: SolverMetrics(
          recursiveCalls: 0,
          candidateChecks: 0,
          assignments: 0,
          backtracks: 0,
          maxDepth: 0,
          duration: stopwatch.elapsed,
          solved: false,
        ),
      );
    }

    final rows = <_ExactCoverRow>[];
    final rowsByColumn = <String, Set<int>>{};
    String cellColumn(int row, int column) => 'cell:$row:$column';
    String rowColumn(int row, int value) => 'row:$row:$value';
    String columnColumn(int column, int value) => 'column:$column:$value';
    String boxColumn(int row, int column, int value) =>
        'box:${row ~/ config.boxRows}:${column ~/ config.boxColumns}:$value';

    for (var row = 0; row < config.size; row++) {
      for (var column = 0; column < config.size; column++) {
        for (final value in config.digits) {
          candidateChecks++;
          emit(SolverEvent(SolverEventType.candidate, row, column, value));
          if (board[row][column] != 0 && board[row][column] != value) {
            continue;
          }
          if (board[row][column] == 0 &&
              !validator.isAllowed(board, row, column, value)) {
            continue;
          }
          final columns = <String>{
            cellColumn(row, column),
            rowColumn(row, value),
            columnColumn(column, value),
            if (config.hasBoxes) boxColumn(row, column, value),
          };
          final rowId = rows.length;
          rows.add(_ExactCoverRow(row, column, value, columns));
          for (final constraint in columns) {
            rowsByColumn.putIfAbsent(constraint, () => <int>{}).add(rowId);
          }
        }
      }
    }

    final uncovered = rowsByColumn.keys.toSet();
    final activeRows = Set<int>.from(List.generate(rows.length, (i) => i));

    bool search(int depth) {
      recursiveCalls++;
      if (depth > maxDepth) maxDepth = depth;
      if (uncovered.isEmpty) {
        emit(const SolverEvent(SolverEventType.solved, -1, -1, 0));
        return true;
      }
      String? selectedColumn;
      Set<int>? selectedRows;
      for (final column in uncovered) {
        final available =
            rowsByColumn[column]!.where(activeRows.contains).toSet();
        if (available.isEmpty) return false;
        if (selectedRows == null || available.length < selectedRows.length) {
          selectedColumn = column;
          selectedRows = available;
        }
      }
      if (selectedColumn == null || selectedRows == null) return false;
      for (final rowId in selectedRows) {
        final choice = rows[rowId];
        final previousColumns = Set<String>.from(uncovered);
        final previousRows = Set<int>.from(activeRows);
        final covered = choice.columns.intersection(uncovered);
        final conflictingRows = <int>{};
        for (final coveredColumn in covered) {
          conflictingRows.addAll(rowsByColumn[coveredColumn]!);
        }
        uncovered.removeAll(covered);
        activeRows.removeAll(conflictingRows);
        board[choice.row][choice.column] = choice.value;
        assignments++;
        emit(SolverEvent(SolverEventType.assignment, choice.row, choice.column,
            choice.value));
        if (search(depth + 1)) return true;
        uncovered
          ..clear()
          ..addAll(previousColumns);
        activeRows
          ..clear()
          ..addAll(previousRows);
        board[choice.row][choice.column] = puzzle[choice.row][choice.column];
        backtracks++;
        emit(SolverEvent(SolverEventType.backtrack, choice.row, choice.column,
            choice.value));
        emit(SolverEvent(SolverEventType.rejection, choice.row, choice.column,
            choice.value));
      }
      return false;
    }

    final solved = search(0);
    stopwatch.stop();
    return SolverRun(
      solution: board,
      events: List.unmodifiable(events),
      metrics: SolverMetrics(
        recursiveCalls: recursiveCalls,
        candidateChecks: candidateChecks,
        assignments: assignments,
        backtracks: backtracks,
        maxDepth: maxDepth,
        duration: stopwatch.elapsed,
        solved: solved,
      ),
    );
  }
}
