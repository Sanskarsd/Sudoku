import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import '../sudoku/domain/engine/difficulty_evaluator.dart';
import '../sudoku/domain/engine/technique_explainer.dart';
import '../sudoku/domain/models/sudoku_config.dart';

class LearningModeScreen extends StatefulWidget {
  const LearningModeScreen({super.key});

  @override
  State<LearningModeScreen> createState() => _LearningModeScreenState();
}

class _LearningModeScreenState extends State<LearningModeScreen> {
  static const _example = [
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

  final evaluator = const DifficultyEvaluator(SudokuConfig.classic);
  late final DifficultyResult result =
      evaluator.evaluate(_example.map(List<int>.of).toList(growable: false));
  SudokuTechnique selected = SudokuTechnique.nakedSingle;

  TechniqueStep? get step {
    for (final candidate in result.techniques) {
      if (candidate.technique == selected) return candidate;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final current = step;
    final explanation = current == null
        ? null
        : TechniqueExplanation.fromStep(current, SudokuConfig.classic);
    return Scaffold(
      appBar: AppBar(title: const Text('Learning Mode')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SudokuSpacing.lg),
          children: [
            Text('Learn the next deduction',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: SudokuSpacing.xs),
            Text(
                'Choose a technique and inspect evidence from a real evaluator run.',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: SudokuSpacing.md),
            DropdownButtonFormField<SudokuTechnique>(
              initialValue: selected,
              decoration: const InputDecoration(labelText: 'Technique lesson'),
              items: SudokuTechnique.values
                  .map((value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.label),
                      ))
                  .toList(),
              onChanged: (value) => setState(() {
                if (value != null) selected = value;
              }),
            ),
            const SizedBox(height: SudokuSpacing.md),
            _board(context, current),
            const SizedBox(height: SudokuSpacing.md),
            if (explanation == null)
              AppCard(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No ${selected.label} deduction in this example.',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: SudokuSpacing.xs),
                  const Text(
                      'Choose another technique to inspect recorded evidence.'),
                ],
              ))
            else
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(explanation.technique,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: SudokuSpacing.xs),
                    Text(explanation.target),
                    const SizedBox(height: SudokuSpacing.md),
                    Text('Why it works',
                        style: Theme.of(context).textTheme.labelLarge),
                    ...explanation.reasoning.map((line) => Padding(
                          padding: const EdgeInsets.only(top: SudokuSpacing.xs),
                          child: Text('• $line'),
                        )),
                    const SizedBox(height: SudokuSpacing.md),
                    Text('Deduction',
                        style: Theme.of(context).textTheme.labelLarge),
                    Text(explanation.deduction),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _board(BuildContext context, TechniqueStep? current) {
    final highlighted = <(int, int)>{};
    if (current != null) {
      highlighted.addAll(current.reasoning.patternCells
          .map((cell) => (cell.row, cell.column)));
      highlighted.addAll(current.reasoning.eliminations
          .map((cell) => (cell.row, cell.column)));
      if (current.placement case final placement?) {
        highlighted.add((placement.$1, placement.$2));
      }
    }
    return AppCard(
      padding: const EdgeInsets.all(SudokuSpacing.sm),
      child: AspectRatio(
        aspectRatio: 1,
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 9),
          itemCount: 81,
          itemBuilder: (context, index) {
            final row = index ~/ 9, column = index % 9;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: highlighted.contains((row, column))
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Center(
                child: Text('${_example[row][column]}',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
            );
          },
        ),
      ),
    );
  }
}
