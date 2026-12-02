import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_master/features/learning/learning_mode_screen.dart';
import 'package:sudoku_master/features/sudoku/domain/engine/difficulty_evaluator.dart';

void main() {
  testWidgets('selected unavailable technique does not show stale evidence',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LearningModeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Naked single'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<SudokuTechnique>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Box-line reduction').last);
    await tester.pumpAndSettle();

    expect(find.text('Naked single'), findsNothing);
    expect(find.text('Target: R5C6'), findsNothing);
  });
}
