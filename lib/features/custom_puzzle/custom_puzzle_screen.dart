import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import '../sudoku/domain/engine/sudoku_solver.dart';
import '../sudoku/domain/models/sudoku_config.dart';

class CustomPuzzleScreen extends StatefulWidget {
  const CustomPuzzleScreen({super.key});

  @override
  State<CustomPuzzleScreen> createState() => _CustomPuzzleScreenState();
}

class _CustomPuzzleScreenState extends State<CustomPuzzleScreen> {
  SudokuMode mode = SudokuMode.classic;
  late List<List<int>> board = _empty(SudokuConfig.classic.size);
  String? message;
  bool busy = false;

  SudokuConfig get config => SudokuConfig.fromMode(mode);

  static List<List<int>> _empty(int size) =>
      List.generate(size, (_) => List.filled(size, 0));

  void _changeMode(SudokuMode? next) {
    if (next == null) return;
    setState(() {
      mode = next;
      board = _empty(SudokuConfig.fromMode(next).size);
      message = null;
    });
  }

  void _validate() {
    final solver = SudokuSolver(config);
    if (!solver.isValid(board)) {
      setState(
          () => message = 'Invalid puzzle: duplicate or unsupported values.');
      return;
    }
    setState(() => busy = true);
    final solutions = solver.countSolutions(board);
    setState(() {
      busy = false;
      message = switch (solutions) {
        0 => 'No solution exists for this puzzle.',
        1 => 'This puzzle has a unique solution.',
        _ => 'This puzzle has multiple solutions.',
      };
    });
  }

  void _solve() {
    final solver = SudokuSolver(config);
    if (!solver.isValid(board)) {
      setState(() => message = 'Fix the invalid entries before solving.');
      return;
    }
    final solved = solver.solve(board);
    setState(
        () => message = solved ? 'Solution found.' : 'No solution exists.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Custom Puzzle')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SudokuSpacing.lg),
          children: [
            Text('Build your own puzzle',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: SudokuSpacing.xs),
            Text('Enter 0 or leave a cell blank for an empty square.',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: SudokuSpacing.md),
            DropdownButtonFormField<SudokuMode>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: 'Board type'),
              items: SudokuMode.values
                  .map((value) => DropdownMenuItem(
                        value: value,
                        child: Text(SudokuConfig.fromMode(value).label),
                      ))
                  .toList(),
              onChanged: _changeMode,
            ),
            const SizedBox(height: SudokuSpacing.md),
            AppCard(
              padding: const EdgeInsets.all(SudokuSpacing.sm),
              child: AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: config.size,
                  ),
                  itemCount: config.size * config.size,
                  itemBuilder: (context, index) {
                    final row = index ~/ config.size;
                    final column = index % config.size;
                    return TextFormField(
                      key: ValueKey('custom-$row-$column'),
                      initialValue: board[row][column] == 0
                          ? ''
                          : '${board[row][column]}',
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 1,
                      decoration: const InputDecoration(
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (value) {
                        final parsed = int.tryParse(value) ?? 0;
                        setState(() => board[row][column] =
                            parsed >= 1 && parsed <= config.size ? parsed : 0);
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: SudokuSpacing.md),
            Wrap(
              spacing: SudokuSpacing.sm,
              runSpacing: SudokuSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : _validate,
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Validate'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _solve,
                  icon: const Icon(Icons.auto_fix_high_outlined),
                  label: const Text('Solve'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() {
                    board = _empty(config.size);
                    message = null;
                  }),
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Clear all'),
                ),
              ],
            ),
            if (message != null) ...[
              const SizedBox(height: SudokuSpacing.md),
              Text(message!, style: Theme.of(context).textTheme.titleMedium),
            ],
          ],
        ),
      ),
    );
  }
}
