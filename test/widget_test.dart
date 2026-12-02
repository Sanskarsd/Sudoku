import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sudoku_master/app/app.dart';
import 'package:sudoku_master/data/database/local_database.dart';

void main() {
  setUpAll(() {
    LocalDatabase.configureForCurrentPlatform();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  testWidgets('home screen shows game setup and simplified mini rules',
      (tester) async {
    await tester.runAsync(() async {
      await LocalDatabase.instance.database;
    });
    await tester.pumpWidget(const ProviderScope(child: SudokuMasterApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Sudoku Master'), findsOneWidget);
    expect(find.text('New game'), findsOneWidget);
    await tester.tap(find.text('Mini'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Easy is its only difficulty.'), findsOneWidget);
  });
}
