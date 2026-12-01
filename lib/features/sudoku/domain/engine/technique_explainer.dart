import '../models/sudoku_config.dart';
import 'difficulty_evaluator.dart';

/// Human-readable explanation built solely from evidence captured by the
/// evaluator when it applied a [TechniqueStep].
class TechniqueExplanation {
  const TechniqueExplanation({
    required this.technique,
    required this.target,
    required this.candidateReferences,
    required this.reasoning,
    required this.deduction,
  });

  final String technique;
  final String target;
  final List<String> candidateReferences;
  final List<String> reasoning;
  final String deduction;

  factory TechniqueExplanation.fromStep(
      TechniqueStep step, SudokuConfig config) {
    final evidence = step.reasoning;
    final placement = step.placement;
    final target = placement == null
        ? evidence.eliminations
            .map((e) => _cell(e.row, e.column))
            .toSet()
            .join(', ')
        : _cell(placement.$1, placement.$2);
    final candidates = <String>[
      for (final cell in evidence.patternCells)
        '${_cell(cell.row, cell.column)} candidates ${_set(cell.candidates)}',
      ..._groupEliminations(evidence.eliminations),
    ];

    final explanation = switch (step.technique) {
      SudokuTechnique.nakedSingle => _nakedSingle(step),
      SudokuTechnique.hiddenSingle => _hiddenSingle(step, config),
      SudokuTechnique.nakedPair ||
      SudokuTechnique.nakedTriple ||
      SudokuTechnique.nakedQuad =>
        _nakedSubset(step, config),
      SudokuTechnique.hiddenPair ||
      SudokuTechnique.hiddenTriple ||
      SudokuTechnique.hiddenQuad =>
        _hiddenSubset(step, config),
      SudokuTechnique.pointing => _pointing(step, config),
      SudokuTechnique.boxLine => _boxLine(step, config),
      SudokuTechnique.xWing || SudokuTechnique.swordfish => _fish(step),
    };

    return TechniqueExplanation(
      technique: step.technique.label,
      target: placement == null ? 'Eliminations: $target' : 'Target: $target',
      candidateReferences: List.unmodifiable(candidates),
      reasoning: List.unmodifiable(explanation.$1),
      deduction: explanation.$2,
    );
  }

  static (List<String>, String) _nakedSingle(TechniqueStep step) {
    final p = step.placement!;
    final cell = _cell(p.$1, p.$2);
    final candidates = _set(step.reasoning.patternCells.single.candidates);
    return (
      ['$cell has only one legal candidate: $candidates.'],
      'Place ${p.$3} in $cell because no other value is legal there.'
    );
  }

  static (List<String>, String) _hiddenSingle(
      TechniqueStep step, SudokuConfig config) {
    final p = step.placement!;
    final unit = _unit(step.reasoning.unit!, config);
    final cell = _cell(p.$1, p.$2);
    return (
      ['$unit has only one candidate location for ${p.$3}: $cell.'],
      'Place ${p.$3} in $cell to satisfy the missing value in $unit.'
    );
  }

  static (List<String>, String) _nakedSubset(
      TechniqueStep step, SudokuConfig config) {
    final evidence = step.reasoning;
    final cells = evidence.patternCells.map((p) => _cell(p.row, p.column));
    final digits = _set(evidence.digits);
    final unit = _unit(evidence.unit!, config);
    return (
      [
        'In $unit, ${cells.join(' and ')} have candidate sets whose union is $digits.',
        'These ${evidence.patternCells.length} cells must contain those same ${evidence.patternCells.length} values, so no other cell in $unit can use them.'
      ],
      'Remove the listed candidates from the affected cells in $unit.'
    );
  }

  static (List<String>, String) _hiddenSubset(
      TechniqueStep step, SudokuConfig config) {
    final evidence = step.reasoning;
    final cells = evidence.patternCells.map((p) => _cell(p.row, p.column));
    final digits = _set(evidence.digits);
    final unit = _unit(evidence.unit!, config);
    return (
      [
        'In $unit, $digits can occur only in ${cells.join(' and ')}.',
        'Those cells must contain these ${evidence.patternCells.length} values, so their other candidates can be removed.'
      ],
      'Keep $digits in the listed cells and remove only the other candidates shown below.'
    );
  }

  static (List<String>, String) _pointing(
      TechniqueStep step, SudokuConfig config) {
    final evidence = step.reasoning;
    final unit = _unit(evidence.unit!, config);
    final cells = evidence.patternCells;
    final digit = evidence.digits.single;
    final sameRow = cells.every((p) => p.row == cells.first.row);
    final line = sameRow
        ? 'row ${cells.first.row + 1}'
        : 'column ${cells.first.column + 1}';
    final positions = cells.map((p) => _cell(p.row, p.column)).join(', ');
    return (
      [
        'In $unit, candidate $digit is confined to $positions, all on the same $line.',
        'The digit must therefore occupy one of those positions inside the box, so it cannot occur in the other cells of that $line outside the box.'
      ],
      'Remove candidate $digit from the listed cells outside $unit.'
    );
  }

  static (List<String>, String) _boxLine(
      TechniqueStep step, SudokuConfig config) {
    final evidence = step.reasoning;
    final unit = _unit(evidence.unit!, config);
    final first = evidence.patternCells.first;
    final originRow = first.row ~/ config.boxRows * config.boxRows;
    final originColumn = first.column ~/ config.boxColumns * config.boxColumns;
    final box = _boxLabel(originRow, originColumn, config);
    final digit = evidence.digits.single;
    final positions =
        evidence.patternCells.map((p) => _cell(p.row, p.column)).join(', ');
    return (
      [
        'In $unit, every candidate location for $digit is in $box: $positions.',
        'The line must place $digit inside that box, so other cells in $box outside $unit cannot contain it.'
      ],
      'Remove candidate $digit from the listed cells in $box.'
    );
  }

  static (List<String>, String) _fish(TechniqueStep step) {
    final evidence = step.reasoning;
    final baseName = evidence.fishBaseRows! ? 'rows' : 'columns';
    final coverName = evidence.fishBaseRows! ? 'columns' : 'rows';
    final bases = _set(evidence.fishBaseUnits.map((i) => i + 1));
    final covers = _set(evidence.fishCoverUnits.map((i) => i + 1));
    final digit = evidence.digits.single;
    return (
      [
        'For $digit, the candidate positions in $baseName $bases are restricted to $coverName $covers.',
        'Those cover $coverName must contain the digit on the selected base $baseName, so other cells in the cover $coverName cannot contain it.'
      ],
      'Remove candidate $digit from the listed cells outside the selected base $baseName.'
    );
  }

  static String _unit(TechniqueUnit unit, SudokuConfig config) =>
      switch (unit.kind) {
        SudokuUnitKind.row => 'row ${unit.index + 1}',
        SudokuUnitKind.column => 'column ${unit.index + 1}',
        SudokuUnitKind.box => _boxLabel(
            unit.index ~/ (config.size ~/ config.boxColumns) * config.boxRows,
            unit.index % (config.size ~/ config.boxColumns) * config.boxColumns,
            config,
          ),
      };

  static String _boxLabel(
      int originRow, int originColumn, SudokuConfig config) {
    final firstRow = originRow + 1;
    final lastRow = originRow + config.boxRows;
    final firstColumn = originColumn + 1;
    final lastColumn = originColumn + config.boxColumns;
    return 'box R$firstRow–R$lastRow, C$firstColumn–C$lastColumn';
  }

  static String _cell(int row, int column) => 'R${row + 1}C${column + 1}';

  static String _set(Iterable<int> values) =>
      '{${(values.toList()..sort()).join(', ')}}';

  static List<String> _groupEliminations(
      List<TechniqueCandidateElimination> eliminations) {
    final byCell = <(int, int), List<int>>{};
    for (final item in eliminations) {
      byCell.putIfAbsent((item.row, item.column), () => []).add(item.digit);
    }
    return [
      for (final entry in byCell.entries)
        '${_cell(entry.key.$1, entry.key.$2)}: remove ${_set(entry.value)}',
    ];
  }
}
