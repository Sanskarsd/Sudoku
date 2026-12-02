import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sudoku_master/app/theme.dart';
import 'package:sudoku_master/features/settings/game_settings.dart';
import 'package:sudoku_master/features/settings/settings_screen.dart';
import 'package:sudoku_master/features/settings/theme_settings.dart';

void main() {
  test('AMOLED is the default theme with the default accent', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), AppThemeMode.amoled);
    expect(container.read(accentColorProvider), AppTheme.defaultAccentColor);
  });

  test('changing the accent keeps AMOLED surfaces pure black', () {
    final theme = AppTheme.amoled(seedColor: Colors.deepPurple);

    expect(theme.colorScheme.surface, Colors.black);
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.colorScheme.primary, isNot(AppTheme.defaultAccentColor));
  });

  test('number pad is visible by default and can be hidden', () {
    const settings = GameSettings();
    expect(settings.showNumberPad, isTrue);
    expect(settings.copyWith(showNumberPad: false).showNumberPad, isFalse);
  });

  test('developer mode is disabled by default and can be enabled', () {
    const settings = GameSettings();
    expect(settings.developerMode, isFalse);
    expect(settings.copyWith(developerMode: true).developerMode, isTrue);
  });

  testWidgets('theme and accent selections are saved from Settings',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Control room'), findsOneWidget);
    expect(find.text('Shape your perfect solve'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Dark'));
    await tester.pump();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), AppThemeMode.dark);

    await tester.ensureVisible(find.text('Choose'));
    await tester.pump();
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blue'));
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();
    expect(container.read(accentColorProvider), const Color(0xff82b1ff));

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('theme_mode'), 'dark');
    expect(
      preferences.getInt('accent_color'),
      const Color(0xff82b1ff).toARGB32(),
    );
  });

  testWidgets('hiding number pad shows a working swipe demo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Show number pad'), 500,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Show number pad'));
    await tester.pumpAndSettle();
    expect(find.text('Try swipe entry'), findsOneWidget);
    expect(find.text('Selected: 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-swipe-demo')), findsOneWidget);
  });

  testWidgets('data action rows keep readable text width on narrow screens',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Clear saved games'), 500,
        scrollable: find.byType(Scrollable).first);

    expect(
        tester.getSize(find.text('Clear saved games')).width, greaterThan(100));
  });
}
