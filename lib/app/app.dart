import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/settings/theme_settings.dart';
import 'router.dart';
import 'theme.dart';

class SudokuMasterApp extends ConsumerWidget {
  const SudokuMasterApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final accentColor = ref.watch(accentColorProvider);
    final usesAmoled = mode == AppThemeMode.amoled;
    return MaterialApp.router(
      title: 'Sudoku Master',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedColor: accentColor),
      darkTheme: usesAmoled
          ? AppTheme.amoled(seedColor: accentColor)
          : AppTheme.dark(seedColor: accentColor),
      themeMode: switch (mode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark || AppThemeMode.amoled => ThemeMode.dark,
      },
      routerConfig: appRouter,
    );
  }
}
