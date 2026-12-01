import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/difficulty_evaluator.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/technique_explainer.dart';
import 'package:sudoku_master/features/sudoku/domain/models/sudoku_config.dart';

void main() {
  final fixtures = _techniqueFixtures();

  for (final entry in fixtures.entries) {
    test('${entry.key.label} explanation follows recorded candidate evidence',
        () {
      final explanation =
          TechniqueExplanation.fromStep(entry.value, SudokuConfig.classic);

      expect(explanation.technique, entry.key.label);
      expect(explanation.reasoning, isNotEmpty);
      expect(explanation.candidateReferences, isNotEmpty);
      for (final elimination in entry.value.reasoning.eliminations) {
        expect(
          explanation.candidateReferences,
          contains(
            'R${elimination.row + 1}C${elimination.column + 1}: remove {${elimination.digit}}',
          ),
        );
      }
    });
  }

  test('placement explanation names the evaluator target and actual value', () {
    final step = TechniqueStep(
      technique: SudokuTechnique.nakedSingle,
      eliminations: 0,
      placement: (2, 4, 7),
      reasoning: TechniqueReasoning(
        patternCells: [
          TechniquePatternCell(2, 4, [7])
        ],
        digits: [7],
        eliminations: const [],
      ),
    );
    final explanation =
        TechniqueExplanation.fromStep(step, SudokuConfig.classic);

    expect(explanation.target, 'Target: R3C5');
    expect(explanation.reasoning.single,
        'R3C5 has only one legal candidate: {7}.');
    expect(explanation.deduction, contains('Place 7 in R3C5'));
  });

  test('elimination-only explanation does not claim a placement', () {
    final step = fixtures[SudokuTechnique.nakedPair]!;
    final explanation =
        TechniqueExplanation.fromStep(step, SudokuConfig.classic);

    expect(explanation.target, 'Eliminations: R1C3');
    expect(explanation.deduction, contains('Remove'));
    expect(explanation.deduction, isNot(contains('Place')));
  });

  test('evaluator captures a naked single from a deterministic board fixture',
      () {
    final solution = [
      [1, 2, 3, 4, 5, 6, 7, 8, 9],
      [4, 5, 6, 7, 8, 9, 1, 2, 3],
      [7, 8, 9, 1, 2, 3, 4, 5, 6],
      [2, 3, 4, 5, 6, 7, 8, 9, 1],
      [5, 6, 7, 8, 9, 1, 2, 3, 4],
      [8, 9, 1, 2, 3, 4, 5, 6, 7],
      [3, 4, 5, 6, 7, 8, 9, 1, 2],
      [6, 7, 8, 9, 1, 2, 3, 4, 5],
      [9, 1, 2, 3, 4, 5, 6, 7, 8],
    ];
    final puzzle = solution.map(List<int>.of).toList()..[0][0] = 0;
    final result = DifficultyEvaluator(SudokuConfig.classic).evaluate(puzzle);

    expect(result.solved, isTrue);
    expect(result.techniques.first.technique, SudokuTechnique.nakedSingle);
    expect(result.techniques.first.placement, (0, 0, 1));
    expect(
        result.techniques.first.reasoning.patternCells.single.candidates, [1]);
  });
}

Map<SudokuTechnique, TechniqueStep> _techniqueFixtures() {
  TechniqueStep elimination(
    SudokuTechnique technique, {
    TechniqueUnit? unit,
    List<TechniquePatternCell> pattern = const [],
    List<int> digits = const [],
    bool? fishBaseRows,
    List<int> fishBaseUnits = const [],
    List<int> fishCoverUnits = const [],
    List<TechniqueCandidateElimination> removals = const [],
  }) =>
      TechniqueStep(
        technique: technique,
        eliminations: removals.length,
        reasoning: TechniqueReasoning(
          unit: unit,
          patternCells: pattern,
          digits: digits,
          eliminations: removals,
          fishBaseRows: fishBaseRows,
          fishBaseUnits: fishBaseUnits,
          fishCoverUnits: fishCoverUnits,
        ),
      );

  TechniqueStep subset(SudokuTechnique technique, int size,
      {required bool hidden}) {
    final cells = [
      for (var c = 0; c < size; c++)
        TechniquePatternCell(
          0,
          c,
          hidden
              ? [...List.generate(size, (i) => i + 1), size + 1 + c]
              : List.generate(size, (i) => i + 1),
        ),
    ];
    final selected = List.generate(size, (i) => i + 1);
    final removed = hidden
        ? [
            for (var c = 0; c < size; c++)
              TechniqueCandidateElimination(0, c, size + 1 + c),
          ]
        : [TechniqueCandidateElimination(0, size, 1)];
    return elimination(
      technique,
      unit: const TechniqueUnit(SudokuUnitKind.row, 0),
      pattern: cells,
      digits: selected,
      removals: removed,
    );
  }

  final pointing = elimination(
    SudokuTechnique.pointing,
    unit: const TechniqueUnit(SudokuUnitKind.box, 0),
    pattern: [
      TechniquePatternCell(0, 0, [5]),
      TechniquePatternCell(0, 1, [5]),
    ],
    digits: [5],
    removals: [TechniqueCandidateElimination(0, 3, 5)],
  );
  final boxLine = elimination(
    SudokuTechnique.boxLine,
    unit: const TechniqueUnit(SudokuUnitKind.row, 0),
    pattern: [
      TechniquePatternCell(0, 0, [6]),
      TechniquePatternCell(0, 1, [6]),
    ],
    digits: [6],
    removals: [TechniqueCandidateElimination(1, 2, 6)],
  );

  return {
    SudokuTechnique.nakedSingle: TechniqueStep(
      technique: SudokuTechnique.nakedSingle,
      eliminations: 0,
      placement: (0, 0, 1),
      reasoning: TechniqueReasoning(
        patternCells: [
          TechniquePatternCell(0, 0, [1])
        ],
        digits: [1],
        eliminations: const [],
      ),
    ),
    SudokuTechnique.hiddenSingle: TechniqueStep(
      technique: SudokuTechnique.hiddenSingle,
      eliminations: 0,
      placement: (0, 0, 2),
      reasoning: TechniqueReasoning(
        unit: const TechniqueUnit(SudokuUnitKind.column, 0),
        patternCells: [
          TechniquePatternCell(0, 0, [2, 4])
        ],
        digits: [2],
        eliminations: const [],
      ),
    ),
    SudokuTechnique.nakedPair:
        subset(SudokuTechnique.nakedPair, 2, hidden: false),
    SudokuTechnique.hiddenPair:
        subset(SudokuTechnique.hiddenPair, 2, hidden: true),
    SudokuTechnique.pointing: pointing,
    SudokuTechnique.boxLine: boxLine,
    SudokuTechnique.nakedTriple:
        subset(SudokuTechnique.nakedTriple, 3, hidden: false),
    SudokuTechnique.hiddenTriple:
        subset(SudokuTechnique.hiddenTriple, 3, hidden: true),
    SudokuTechnique.xWing: elimination(
      SudokuTechnique.xWing,
      pattern: [
        TechniquePatternCell(0, 0, [7]),
        TechniquePatternCell(0, 1, [7]),
        TechniquePatternCell(1, 0, [7]),
        TechniquePatternCell(1, 1, [7]),
      ],
      digits: [7],
      fishBaseRows: true,
      fishBaseUnits: [0, 1],
      fishCoverUnits: [0, 1],
      removals: [TechniqueCandidateElimination(2, 0, 7)],
    ),
    SudokuTechnique.swordfish: elimination(
      SudokuTechnique.swordfish,
      pattern: [
        TechniquePatternCell(0, 0, [8]),
        TechniquePatternCell(1, 0, [8]),
        TechniquePatternCell(1, 2, [8]),
        TechniquePatternCell(2, 2, [8]),
        TechniquePatternCell(0, 4, [8]),
        TechniquePatternCell(2, 4, [8]),
      ],
      digits: [8],
      fishBaseRows: false,
      fishBaseUnits: [0, 2, 4],
      fishCoverUnits: [0, 1, 2],
      removals: [TechniqueCandidateElimination(0, 6, 8)],
    ),
    SudokuTechnique.nakedQuad:
        subset(SudokuTechnique.nakedQuad, 4, hidden: false),
    SudokuTechnique.hiddenQuad:
        subset(SudokuTechnique.hiddenQuad, 4, hidden: true),
  };
}
