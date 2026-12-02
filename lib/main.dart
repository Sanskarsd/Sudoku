import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'data/database/local_database.dart';
import 'features/settings/game_settings.dart';
import 'features/settings/theme_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LocalDatabase.configureForCurrentPlatform();
  final preferences = await SharedPreferences.getInstance();
  final savedMode = preferences.getString('theme_mode');
  initialThemeMode = AppThemeMode.values.firstWhere(
    (mode) => mode.name == savedMode,
    orElse: () => AppThemeMode.amoled,
  );
  initialAccentColor = colorFromArgb32(
    preferences.getInt('accent_color') ??
        AppTheme.defaultAccentColor.toARGB32(),
  );
  initialGameSettings = GameSettings(
    highlightMistakes: preferences.getBool('highlight_mistakes') ?? true,
    automaticNotes: preferences.getBool('automatic_notes') ?? true,
    showCandidates: preferences.getBool('show_candidates') ?? false,
    showNumberPad: preferences.getBool('show_number_pad') ?? true,
    developerMode: preferences.getBool('developer_mode') ?? false,
    timerEnabled: preferences.getBool('timer_enabled') ?? true,
    soundEffects: preferences.getBool('sound_effects') ?? true,
    hapticFeedback: preferences.getBool('haptic_feedback') ?? true,
    mistakeLimit: preferences.getInt('mistake_limit'),
  );
  runApp(const ProviderScope(child: SudokuMasterApp()));
}
