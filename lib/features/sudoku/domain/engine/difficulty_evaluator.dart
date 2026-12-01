import '../models/sudoku_config.dart';
import 'sudoku_solver.dart';

enum SudokuTechnique {
  nakedSingle('Naked single', 1, 1),
  hiddenSingle('Hidden single', 1, 2),
  nakedPair('Naked pair', 2, 5),
  hiddenPair('Hidden pair', 2, 6),
  pointing('Pointing pair / triple', 3, 8),
  boxLine('Box-line reduction', 3, 8),
  nakedTriple('Naked triple', 4, 10),
  hiddenTriple('Hidden triple', 4, 12),
  xWing('X-Wing', 5, 18),
  swordfish('Swordfish', 6, 24),
  nakedQuad('Naked quad', 6, 20),
  hiddenQuad('Hidden quad', 6, 22);

  const SudokuTechnique(this.label, this.rank, this.weight);
  final String label;
  final int rank;
  final int weight;
}

enum SudokuUnitKind { row, column, box }

class TechniqueUnit {
  const TechniqueUnit(this.kind, this.index);
  final SudokuUnitKind kind;
  // One-based only at presentation time; here indexes are zero-based.
  final int index;
}

class TechniquePatternCell {
  TechniquePatternCell(this.row, this.column, Iterable<int> candidates)
      : candidates = List.unmodifiable(candidates.toList()..sort());

  final int row;
  final int column;
  final List<int> candidates;
}

class TechniqueCandidateElimination {
  const TechniqueCandidateElimination(this.row, this.column, this.digit);
  final int row;
  final int column;
  final int digit;
}

/// Board facts captured at the moment a technique changes the evaluator's
/// working candidate grid. It intentionally describes evidence, not prose.
class TechniqueReasoning {
  TechniqueReasoning({
    this.unit,
    required Iterable<TechniquePatternCell> patternCells,
    required Iterable<int> digits,
    required Iterable<TechniqueCandidateElimination> eliminations,
    this.fishBaseRows,
    Iterable<int> fishBaseUnits = const [],
    Iterable<int> fishCoverUnits = const [],
  })  : patternCells = List.unmodifiable(patternCells),
        digits = List.unmodifiable(digits.toList()..sort()),
        eliminations = List.unmodifiable(eliminations),
        fishBaseUnits = List.unmodifiable(fishBaseUnits.toList()..sort()),
        fishCoverUnits = List.unmodifiable(fishCoverUnits.toList()..sort());

  final TechniqueUnit? unit;
  final List<TechniquePatternCell> patternCells;
  final List<int> digits;
  final List<TechniqueCandidateElimination> eliminations;
  final bool? fishBaseRows;
  final List<int> fishBaseUnits;
  final List<int> fishCoverUnits;
}

class TechniqueStep {
  const TechniqueStep({
    required this.technique,
    required this.eliminations,
    required this.reasoning,
    this.placement,
  });
  final SudokuTechnique technique;
  final int eliminations;
  final (int, int, int)? placement;
  final TechniqueReasoning reasoning;
}

class _PlacementDeduction {
  const _PlacementDeduction(
      this.row, this.column, this.digit, this.technique, this.reasoning);
  final int row;
  final int column;
  final int digit;
  final SudokuTechnique technique;
  final TechniqueReasoning reasoning;
}

class _EliminationDeduction {
  const _EliminationDeduction(
      this.technique, this.reasoning, this.eliminations);
  final SudokuTechnique technique;
  final TechniqueReasoning reasoning;
  final List<TechniqueCandidateElimination> eliminations;
}

class DifficultyResult {
  const DifficultyResult({
    required this.solved,
    required this.supported,
    required this.score,
    required this.steps,
    required this.techniques,
    required this.hardestTechnique,
    required this.eliminations,
    this.classification,
    this.failureReason,
  });

  final bool solved;
  final bool supported;
  final int score;
  final int steps;
  final List<TechniqueStep> techniques;
  final String hardestTechnique;
  final int eliminations;
  final SudokuDifficulty? classification;
  final String? failureReason;
  List<String> get techniqueNames =>
      techniques.map((s) => s.technique.label).toList(growable: false);
}

class DifficultyThresholds {
  const DifficultyThresholds({
    this.easyMaxRank = 1,
    this.mediumMaxRank = 3,
    this.hardMaxRank = 5,
    this.scoreWeights = const {},
    this.mediumScoreFraction = .30,
    this.hardScoreFraction = .60,
    this.expertScoreFraction = .80,
  });

  final int easyMaxRank;
  final int mediumMaxRank;
  final int hardMaxRank;
  final Map<SudokuTechnique, int> scoreWeights;
  final double mediumScoreFraction;
  final double hardScoreFraction;
  final double expertScoreFraction;

  int weightFor(SudokuTechnique technique) =>
      scoreWeights[technique] ?? technique.weight;

  SudokuDifficulty? classify({
    required int rank,
    required int score,
    required int boardSize,
  }) {
    final techniqueLevel = rank <= easyMaxRank
        ? 0
        : rank <= mediumMaxRank
            ? 1
            : rank <= hardMaxRank
                ? 2
                : rank <= SudokuTechnique.swordfish.rank
                    ? 3
                    : -1;
    if (techniqueLevel < 0) return null;

    // Total logical work distinguishes long, multi-step puzzles that use the
    // same basic technique set. This is based on recorded placements and
    // candidate eliminations, never on the number of clues.
    final cells = boardSize * boardSize;
    final scoreLevel = score >= (cells * expertScoreFraction).ceil()
        ? 3
        : score >= (cells * hardScoreFraction).ceil()
            ? 2
            : score >= (cells * mediumScoreFraction).ceil()
                ? 1
                : 0;
    return SudokuDifficulty
        .values[techniqueLevel > scoreLevel ? techniqueLevel : scoreLevel];
  }
}

class DifficultyEvaluator {
  const DifficultyEvaluator(this.config,
      {this.thresholds = const DifficultyThresholds()});
  final SudokuConfig config;
  final DifficultyThresholds thresholds;

  DifficultyResult evaluate(List<List<int>> puzzle) {
    final solver = SudokuSolver(config);
    if (!solver.isValid(puzzle)) {
      return _failure('Puzzle has conflicting clues.');
    }
    final board = puzzle.map(List<int>.of).toList();
    final candidates = List.generate(
        config.size,
        (r) => List.generate(
            config.size,
            (c) => board[r][c] == 0
                ? solver.candidates(board, r, c).toSet()
                : <int>{}));
    final units = _units();
    final steps = <TechniqueStep>[];
    var score = 0;
    var eliminationCount = 0;
    final safetyLimit = config.size * config.size * config.size * 8;

    for (var turn = 0; turn < safetyLimit; turn++) {
      if (_hasContradiction(board, candidates, units)) {
        return _failure('Candidate deductions produced a contradiction.', steps,
            score, eliminationCount);
      }
      final single = _findSingle(board, candidates, units);
      if (single != null) {
        if (!_place(board, candidates, units, single.row, single.column,
            single.digit)) {
          return _failure('Logical deduction produced a contradiction.', steps,
              score, eliminationCount);
        }
        steps.add(TechniqueStep(
          technique: single.technique,
          eliminations: 0,
          placement: (single.row, single.column, single.digit),
          reasoning: single.reasoning,
        ));
        score += thresholds.weightFor(single.technique);
        continue;
      }

      final reduction = _findNakedSubset(candidates, units, 2) ??
          _findHiddenSubset(candidates, units, 2);
      if (reduction != null) {
        if (reduction.eliminations.isNotEmpty) {
          steps.add(TechniqueStep(
            technique: reduction.technique,
            eliminations: reduction.eliminations.length,
            reasoning: reduction.reasoning,
          ));
          eliminationCount += reduction.eliminations.length;
          score += thresholds.weightFor(reduction.technique) *
              reduction.eliminations.length;
          continue;
        }
      }
      final intersections = _findPointingOrBoxLine(candidates);
      if (intersections != null && intersections.eliminations.isNotEmpty) {
        steps.add(TechniqueStep(
          technique: intersections.technique,
          eliminations: intersections.eliminations.length,
          reasoning: intersections.reasoning,
        ));
        eliminationCount += intersections.eliminations.length;
        score += thresholds.weightFor(intersections.technique) *
            intersections.eliminations.length;
        continue;
      }
      final largerSubset = _findNakedSubset(candidates, units, 3) ??
          _findHiddenSubset(candidates, units, 3);
      if (largerSubset != null && largerSubset.eliminations.isNotEmpty) {
        steps.add(TechniqueStep(
          technique: largerSubset.technique,
          eliminations: largerSubset.eliminations.length,
          reasoning: largerSubset.reasoning,
        ));
        eliminationCount += largerSubset.eliminations.length;
        score += thresholds.weightFor(largerSubset.technique) *
            largerSubset.eliminations.length;
        continue;
      }
      final quad = _findNakedSubset(candidates, units, 4) ??
          _findHiddenSubset(candidates, units, 4);
      if (quad != null && quad.eliminations.isNotEmpty) {
        steps.add(TechniqueStep(
          technique: quad.technique,
          eliminations: quad.eliminations.length,
          reasoning: quad.reasoning,
        ));
        eliminationCount += quad.eliminations.length;
        score +=
            thresholds.weightFor(quad.technique) * quad.eliminations.length;
        continue;
      }
      final fish = _findFish(candidates, 2) ?? _findFish(candidates, 3);
      if (fish != null && fish.eliminations.isNotEmpty) {
        steps.add(TechniqueStep(
          technique: fish.technique,
          eliminations: fish.eliminations.length,
          reasoning: fish.reasoning,
        ));
        eliminationCount += fish.eliminations.length;
        score +=
            thresholds.weightFor(fish.technique) * fish.eliminations.length;
        continue;
      }
      break;
    }

    final solved = board.every((row) => row.every((v) => v != 0));
    final hardest = steps.isEmpty
        ? null
        : steps
            .map((s) => s.technique)
            .reduce((a, b) => a.rank >= b.rank ? a : b);
    final mini = config.mode == SudokuMode.mini;
    final classification = !solved || mini
        ? null
        : thresholds.classify(
            rank: hardest?.rank ?? 1,
            score: score,
            boardSize: config.size,
          );
    return DifficultyResult(
      solved: solved,
      supported: solved,
      score: score,
      steps: steps.length,
      techniques: List.unmodifiable(steps),
      hardestTechnique:
          hardest?.label ?? (solved ? 'Given values only' : 'Unsupported'),
      eliminations: eliminationCount,
      classification: classification,
      failureReason: solved
          ? null
          : 'Puzzle requires a technique outside the supported logical solver.',
    );
  }

  bool _hasContradiction(List<List<int>> board, List<List<Set<int>>> candidates,
      List<List<(int, int)>> units) {
    for (var r = 0; r < config.size; r++) {
      for (var c = 0; c < config.size; c++) {
        if (board[r][c] == 0 && candidates[r][c].isEmpty) return true;
      }
    }
    for (final unit in units) {
      for (final digit in config.digits) {
        final alreadyPlaced = unit.any((p) => board[p.$1][p.$2] == digit);
        if (!alreadyPlaced &&
            !unit.any((p) => candidates[p.$1][p.$2].contains(digit))) {
          return true;
        }
      }
    }
    return false;
  }

  DifficultyResult _failure(String reason,
          [List<TechniqueStep> steps = const [],
          int score = 0,
          int eliminations = 0]) =>
      DifficultyResult(
        solved: false,
        supported: false,
        score: score,
        steps: steps.length,
        techniques: List.unmodifiable(steps),
        hardestTechnique: 'Invalid',
        eliminations: eliminations,
        failureReason: reason,
      );

  List<List<(int, int)>> _units() {
    final units = <List<(int, int)>>[];
    for (var i = 0; i < config.size; i++) {
      units.add(List.generate(config.size, (c) => (i, c)));
      units.add(List.generate(config.size, (r) => (r, i)));
    }
    if (config.hasBoxes) {
      for (var br = 0; br < config.size ~/ config.boxRows; br++) {
        for (var bc = 0; bc < config.size ~/ config.boxColumns; bc++) {
          units.add([
            for (var r = br * config.boxRows;
                r < (br + 1) * config.boxRows;
                r++)
              for (var c = bc * config.boxColumns;
                  c < (bc + 1) * config.boxColumns;
                  c++)
                (r, c)
          ]);
        }
      }
    }
    return units;
  }

  TechniqueUnit _unitReference(int unitIndex) {
    if (unitIndex < config.size * 2) {
      final index = unitIndex ~/ 2;
      return TechniqueUnit(
        unitIndex.isEven ? SudokuUnitKind.row : SudokuUnitKind.column,
        index,
      );
    }
    final boxIndex = unitIndex - config.size * 2;
    return TechniqueUnit(SudokuUnitKind.box, boxIndex);
  }

  TechniquePatternCell _patternCell(
          List<List<Set<int>>> candidates, (int, int) cell) =>
      TechniquePatternCell(cell.$1, cell.$2, candidates[cell.$1][cell.$2]);

  _PlacementDeduction? _findSingle(List<List<int>> board,
      List<List<Set<int>>> candidates, List<List<(int, int)>> units) {
    for (var r = 0; r < config.size; r++) {
      for (var c = 0; c < config.size; c++) {
        if (board[r][c] == 0 && candidates[r][c].length == 1) {
          final digit = candidates[r][c].single;
          return _PlacementDeduction(
            r,
            c,
            digit,
            SudokuTechnique.nakedSingle,
            TechniqueReasoning(
              patternCells: [TechniquePatternCell(r, c, candidates[r][c])],
              digits: [digit],
              eliminations: const [],
            ),
          );
        }
      }
    }
    for (var unitIndex = 0; unitIndex < units.length; unitIndex++) {
      final unit = units[unitIndex];
      for (final digit in config.digits) {
        final cells =
            unit.where((p) => candidates[p.$1][p.$2].contains(digit)).toList();
        if (cells.length == 1) {
          return _PlacementDeduction(
            cells.single.$1,
            cells.single.$2,
            digit,
            SudokuTechnique.hiddenSingle,
            TechniqueReasoning(
              unit: _unitReference(unitIndex),
              patternCells: [_patternCell(candidates, cells.single)],
              digits: [digit],
              eliminations: const [],
            ),
          );
        }
      }
    }
    return null;
  }

  bool _place(List<List<int>> board, List<List<Set<int>>> candidates,
      List<List<(int, int)>> units, int r, int c, int digit) {
    if (!candidates[r][c].contains(digit)) return false;
    board[r][c] = digit;
    candidates[r][c].clear();
    for (final unit in units) {
      if (!unit.contains((r, c))) continue;
      for (final p in unit) {
        if (p != (r, c)) candidates[p.$1][p.$2].remove(digit);
      }
    }
    return true;
  }

  _EliminationDeduction? _findNakedSubset(
      List<List<Set<int>>> c, List<List<(int, int)>> units, int size) {
    for (var unitIndex = 0; unitIndex < units.length; unitIndex++) {
      final unit = units[unitIndex];
      final cells = unit
          .where(
              (p) => c[p.$1][p.$2].isNotEmpty && c[p.$1][p.$2].length <= size)
          .toList();
      for (final chosen in _combinations(cells, size)) {
        final union = <int>{for (final p in chosen) ...c[p.$1][p.$2]};
        if (union.length != size) continue;
        final overlapsAnotherSubset = unit.any((p) =>
            !chosen.contains(p) &&
            c[p.$1][p.$2].isNotEmpty &&
            c[p.$1][p.$2].difference(union).isEmpty);
        if (overlapsAnotherSubset) continue;
        final removed = <TechniqueCandidateElimination>[];
        for (final p in unit) {
          if (!chosen.contains(p)) {
            for (final digit in union) {
              if (c[p.$1][p.$2].remove(digit)) {
                removed.add(TechniqueCandidateElimination(p.$1, p.$2, digit));
              }
            }
          }
        }
        if (removed.isNotEmpty) {
          return _EliminationDeduction(
            switch (size) {
              2 => SudokuTechnique.nakedPair,
              3 => SudokuTechnique.nakedTriple,
              _ => SudokuTechnique.nakedQuad,
            },
            TechniqueReasoning(
              unit: _unitReference(unitIndex),
              patternCells: chosen.map((p) => _patternCell(c, p)),
              digits: union,
              eliminations: removed,
            ),
            List.unmodifiable(removed),
          );
        }
      }
    }
    return null;
  }

  _EliminationDeduction? _findHiddenSubset(
      List<List<Set<int>>> c, List<List<(int, int)>> units, int size) {
    for (var unitIndex = 0; unitIndex < units.length; unitIndex++) {
      final unit = units[unitIndex];
      for (final digits in _combinations(config.digits, size)) {
        if (digits
            .any((digit) => !unit.any((p) => c[p.$1][p.$2].contains(digit)))) {
          continue;
        }
        final cells =
            unit.where((p) => digits.any(c[p.$1][p.$2].contains)).toList();
        if (cells.length != size) continue;
        final pattern = cells.map((p) => _patternCell(c, p)).toList();
        final removed = <TechniqueCandidateElimination>[];
        final selectedDigits = digits.toSet();
        for (final p in cells) {
          for (final digit in c[p.$1][p.$2].toList()) {
            if (!selectedDigits.contains(digit)) {
              c[p.$1][p.$2].remove(digit);
              removed.add(TechniqueCandidateElimination(p.$1, p.$2, digit));
            }
          }
        }
        if (removed.isNotEmpty) {
          return _EliminationDeduction(
            size == 2
                ? SudokuTechnique.hiddenPair
                : size == 3
                    ? SudokuTechnique.hiddenTriple
                    : SudokuTechnique.hiddenQuad,
            TechniqueReasoning(
              unit: _unitReference(unitIndex),
              patternCells: pattern,
              digits: digits,
              eliminations: removed,
            ),
            List.unmodifiable(removed),
          );
        }
      }
    }
    return null;
  }

  _EliminationDeduction? _findPointingOrBoxLine(List<List<Set<int>>> c) {
    if (!config.hasBoxes) return null;
    final brCount = config.size ~/ config.boxRows,
        bcCount = config.size ~/ config.boxColumns;
    for (var br = 0; br < brCount; br++) {
      for (var bc = 0; bc < bcCount; bc++) {
        final cells = <(int, int)>[];
        for (var r = br * config.boxRows; r < (br + 1) * config.boxRows; r++) {
          for (var col = bc * config.boxColumns;
              col < (bc + 1) * config.boxColumns;
              col++) {
            cells.add((r, col));
          }
        }
        for (final digit in config.digits) {
          final spots =
              cells.where((p) => c[p.$1][p.$2].contains(digit)).toList();
          if (spots.length < 2) continue;
          final boxUnit = TechniqueUnit(SudokuUnitKind.box, br * bcCount + bc);
          if (spots.every((p) => p.$1 == spots.first.$1)) {
            final removed = <TechniqueCandidateElimination>[];
            for (var col = 0; col < config.size; col++) {
              if (col < bc * config.boxColumns ||
                  col >= (bc + 1) * config.boxColumns) {
                if (c[spots.first.$1][col].remove(digit)) {
                  removed.add(TechniqueCandidateElimination(
                      spots.first.$1, col, digit));
                }
              }
            }
            if (removed.isNotEmpty) {
              return _EliminationDeduction(
                SudokuTechnique.pointing,
                TechniqueReasoning(
                  unit: boxUnit,
                  patternCells: spots.map((p) => _patternCell(c, p)),
                  digits: [digit],
                  eliminations: removed,
                ),
                List.unmodifiable(removed),
              );
            }
          }
          if (spots.every((p) => p.$2 == spots.first.$2)) {
            final removed = <TechniqueCandidateElimination>[];
            for (var r = 0; r < config.size; r++) {
              if (r < br * config.boxRows || r >= (br + 1) * config.boxRows) {
                if (c[r][spots.first.$2].remove(digit)) {
                  removed.add(
                      TechniqueCandidateElimination(r, spots.first.$2, digit));
                }
              }
            }
            if (removed.isNotEmpty) {
              return _EliminationDeduction(
                SudokuTechnique.pointing,
                TechniqueReasoning(
                  unit: boxUnit,
                  patternCells: spots.map((p) => _patternCell(c, p)),
                  digits: [digit],
                  eliminations: removed,
                ),
                List.unmodifiable(removed),
              );
            }
          }
        }
      }
    }
    for (var axis = 0; axis < 2; axis++) {
      for (var index = 0; index < config.size; index++) {
        for (final digit in config.digits) {
          final spots = <(int, int)>[];
          for (var i = 0; i < config.size; i++) {
            final p = axis == 0 ? (index, i) : (i, index);
            if (c[p.$1][p.$2].contains(digit)) spots.add(p);
          }
          if (spots.length < 2) continue;
          final box = axis == 0
              ? spots.map((p) => p.$2 ~/ config.boxColumns).toSet()
              : spots.map((p) => p.$1 ~/ config.boxRows).toSet();
          if (box.length != 1) continue;
          final removed = <TechniqueCandidateElimination>[];
          for (var r = 0; r < config.size; r++) {
            for (var col = 0; col < config.size; col++) {
              final onLine = axis == 0 ? r == index : col == index;
              final inBox = axis == 0
                  ? col ~/ config.boxColumns == box.first
                  : r ~/ config.boxRows == box.first;
              if (!onLine && inBox && c[r][col].remove(digit)) {
                removed.add(TechniqueCandidateElimination(r, col, digit));
              }
            }
          }
          if (removed.isNotEmpty) {
            final unit = axis == 0
                ? TechniqueUnit(SudokuUnitKind.row, index)
                : TechniqueUnit(SudokuUnitKind.column, index);
            return _EliminationDeduction(
              SudokuTechnique.boxLine,
              TechniqueReasoning(
                unit: unit,
                patternCells: spots.map((p) => _patternCell(c, p)),
                digits: [digit],
                eliminations: removed,
              ),
              List.unmodifiable(removed),
            );
          }
        }
      }
    }
    return null;
  }

  _EliminationDeduction? _findFish(List<List<Set<int>>> c, int size) {
    // Fish patterns apply to any boxed row/column Sudoku large enough to
    // contain the pattern, including Compact 6×6.
    if (!config.hasBoxes || config.size < size * 2) return null;
    for (var transposed = 0; transposed < 2; transposed++) {
      for (final digit in config.digits) {
        final eligible = <int, List<int>>{};
        for (var major = 0; major < config.size; major++) {
          final minor = <int>[];
          for (var i = 0; i < config.size; i++) {
            final r = transposed == 0 ? major : i,
                col = transposed == 0 ? i : major;
            if (c[r][col].contains(digit)) minor.add(i);
          }
          if (minor.length >= 2 && minor.length <= size) {
            eligible[major] = minor;
          }
        }
        for (final majors in _combinations(eligible.keys.toList(), size)) {
          final cover = {for (final major in majors) ...eligible[major]!};
          if (cover.length != size) continue;
          // A valid fish requires each cover unit to intersect at least two
          // base units. Without this condition, some Swordfish-shaped unions
          // permit an invalid elimination from a cover unit used only once.
          if (cover.any((minor) =>
              majors.where((major) => eligible[major]!.contains(minor)).length <
              2)) {
            continue;
          }
          final pattern = <(int, int)>[
            for (final major in majors)
              for (final minor in eligible[major]!)
                transposed == 0 ? (major, minor) : (minor, major),
          ];
          final removed = <TechniqueCandidateElimination>[];
          for (var major = 0; major < config.size; major++) {
            if (majors.contains(major)) continue;
            for (final minor in cover) {
              final r = transposed == 0 ? major : minor,
                  col = transposed == 0 ? minor : major;
              if (c[r][col].remove(digit)) {
                removed.add(TechniqueCandidateElimination(r, col, digit));
              }
            }
          }
          if (removed.isNotEmpty) {
            return _EliminationDeduction(
              size == 2 ? SudokuTechnique.xWing : SudokuTechnique.swordfish,
              TechniqueReasoning(
                patternCells: pattern.map((p) => _patternCell(c, p)),
                digits: [digit],
                eliminations: removed,
                fishBaseRows: transposed == 0,
                fishBaseUnits: majors,
                fishCoverUnits: cover,
              ),
              List.unmodifiable(removed),
            );
          }
        }
      }
    }
    return null;
  }

  List<List<T>> _combinations<T>(List<T> input, int size) {
    final results = <List<T>>[];
    void walk(int start, List<T> current) {
      if (current.length == size) {
        results.add(List.of(current));
        return;
      }
      for (var i = start; i <= input.length - (size - current.length); i++) {
        current.add(input[i]);
        walk(i + 1, current);
        current.removeLast();
      }
    }

    walk(0, []);
    return results;
  }
}
