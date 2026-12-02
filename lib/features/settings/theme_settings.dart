import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';

enum AppThemeMode { amoled, system, light, dark }

AppThemeMode initialThemeMode = AppThemeMode.amoled;
Color initialAccentColor = AppTheme.defaultAccentColor;

final themeModeProvider =
    StateProvider<AppThemeMode>((ref) => initialThemeMode);
final accentColorProvider = StateProvider<Color>((ref) => initialAccentColor);

Color colorFromArgb32(int value) => Color.fromARGB(
      (value >> 24) & 0xff,
      (value >> 16) & 0xff,
      (value >> 8) & 0xff,
      value & 0xff,
    );
