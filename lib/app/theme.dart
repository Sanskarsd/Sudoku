import 'package:flutter/material.dart';

import 'design_tokens.dart';

@immutable
class SudokuSemanticColors extends ThemeExtension<SudokuSemanticColors> {
  const SudokuSemanticColors({
    required this.selectedCell,
    required this.selectedCellBorder,
    required this.peerCell,
    required this.matchingNumberCell,
    required this.fixedClue,
    required this.playerEntry,
    required this.conflictCell,
    required this.conflictText,
    required this.calculatedCandidate,
    required this.manualNote,
    required this.hint,
    required this.hintSurface,
  });

  final Color selectedCell;
  final Color selectedCellBorder;
  final Color peerCell;
  final Color matchingNumberCell;
  final Color fixedClue;
  final Color playerEntry;
  final Color conflictCell;
  final Color conflictText;
  final Color calculatedCandidate;
  final Color manualNote;
  final Color hint;
  final Color hintSurface;

  @override
  SudokuSemanticColors copyWith({
    Color? selectedCell,
    Color? selectedCellBorder,
    Color? peerCell,
    Color? matchingNumberCell,
    Color? fixedClue,
    Color? playerEntry,
    Color? conflictCell,
    Color? conflictText,
    Color? calculatedCandidate,
    Color? manualNote,
    Color? hint,
    Color? hintSurface,
  }) =>
      SudokuSemanticColors(
        selectedCell: selectedCell ?? this.selectedCell,
        selectedCellBorder: selectedCellBorder ?? this.selectedCellBorder,
        peerCell: peerCell ?? this.peerCell,
        matchingNumberCell: matchingNumberCell ?? this.matchingNumberCell,
        fixedClue: fixedClue ?? this.fixedClue,
        playerEntry: playerEntry ?? this.playerEntry,
        conflictCell: conflictCell ?? this.conflictCell,
        conflictText: conflictText ?? this.conflictText,
        calculatedCandidate: calculatedCandidate ?? this.calculatedCandidate,
        manualNote: manualNote ?? this.manualNote,
        hint: hint ?? this.hint,
        hintSurface: hintSurface ?? this.hintSurface,
      );

  @override
  SudokuSemanticColors lerp(
      covariant ThemeExtension<SudokuSemanticColors>? other, double t) {
    if (other is! SudokuSemanticColors) return this;
    return SudokuSemanticColors(
      selectedCell: Color.lerp(selectedCell, other.selectedCell, t)!,
      selectedCellBorder:
          Color.lerp(selectedCellBorder, other.selectedCellBorder, t)!,
      peerCell: Color.lerp(peerCell, other.peerCell, t)!,
      matchingNumberCell:
          Color.lerp(matchingNumberCell, other.matchingNumberCell, t)!,
      fixedClue: Color.lerp(fixedClue, other.fixedClue, t)!,
      playerEntry: Color.lerp(playerEntry, other.playerEntry, t)!,
      conflictCell: Color.lerp(conflictCell, other.conflictCell, t)!,
      conflictText: Color.lerp(conflictText, other.conflictText, t)!,
      calculatedCandidate:
          Color.lerp(calculatedCandidate, other.calculatedCandidate, t)!,
      manualNote: Color.lerp(manualNote, other.manualNote, t)!,
      hint: Color.lerp(hint, other.hint, t)!,
      hintSurface: Color.lerp(hintSurface, other.hintSurface, t)!,
    );
  }
}

extension SudokuSemanticTheme on BuildContext {
  SudokuSemanticColors get sudokuColors =>
      Theme.of(this).extension<SudokuSemanticColors>()!;
}

class AppTheme {
  static const _green = Color(0xff176b5c);
  static const _greenLight = Color(0xff8cd6c4);

  static ThemeData light() {
    final colors = ColorScheme.fromSeed(
      seedColor: _green,
      brightness: Brightness.light,
    ).copyWith(
      primary: const Color(0xff176b5c),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xffc9eee4),
      onPrimaryContainer: const Color(0xff002019),
      secondary: const Color(0xff50645d),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xffd4e8df),
      onSecondaryContainer: const Color(0xff0d1f19),
      tertiary: const Color(0xff595f88),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xffe2e4ff),
      onTertiaryContainer: const Color(0xff141a40),
      error: const Color(0xffb3261e),
      onError: Colors.white,
      errorContainer: const Color(0xffffdad6),
      onErrorContainer: const Color(0xff410002),
      surface: const Color(0xfff7faf8),
      onSurface: const Color(0xff191d1b),
      surfaceContainerLow: const Color(0xfff0f4f1),
      surfaceContainer: const Color(0xffe9efeb),
      surfaceContainerHigh: const Color(0xffe4eae6),
      surfaceContainerHighest: const Color(0xffdfe6e1),
      onSurfaceVariant: const Color(0xff414a45),
      outline: const Color(0xff727a75),
      outlineVariant: const Color(0xffc2ccc6),
    );
    return _build(colors);
  }

  static ThemeData dark() {
    final colors = ColorScheme.fromSeed(
      seedColor: _greenLight,
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xff8cd6c4),
      onPrimary: const Color(0xff00382e),
      primaryContainer: const Color(0xff005143),
      onPrimaryContainer: const Color(0xffb1f1dd),
      secondary: const Color(0xffb6ccc2),
      onSecondary: const Color(0xff22352e),
      secondaryContainer: const Color(0xff384b44),
      onSecondaryContainer: const Color(0xffd2e8de),
      tertiary: const Color(0xffc1c4f5),
      onTertiary: const Color(0xff292f56),
      tertiaryContainer: const Color(0xff41466e),
      onTertiaryContainer: const Color(0xffe1e0ff),
      error: const Color(0xffffb4ab),
      onError: const Color(0xff690005),
      errorContainer: const Color(0xff93000a),
      onErrorContainer: const Color(0xffffdad6),
      surface: const Color(0xff101512),
      onSurface: const Color(0xffe0e4e0),
      surfaceContainerLow: const Color(0xff171d19),
      surfaceContainer: const Color(0xff1c231f),
      surfaceContainerHigh: const Color(0xff232b26),
      surfaceContainerHighest: const Color(0xff29312d),
      onSurfaceVariant: const Color(0xffc1cbc4),
      outline: const Color(0xff89938d),
      outlineVariant: const Color(0xff414a45),
    );
    return _build(colors);
  }

  static ThemeData _build(ColorScheme colors) {
    final textTheme = Typography.material2021().black.copyWith(
          displaySmall: const TextStyle(
              fontSize: 36, height: 1.12, fontWeight: FontWeight.w600),
          headlineMedium: const TextStyle(
              fontSize: 28, height: 1.2, fontWeight: FontWeight.w600),
          headlineSmall: const TextStyle(
              fontSize: 24, height: 1.25, fontWeight: FontWeight.w600),
          titleLarge: const TextStyle(
              fontSize: 20, height: 1.3, fontWeight: FontWeight.w600),
          titleMedium: const TextStyle(
              fontSize: 16, height: 1.35, fontWeight: FontWeight.w600),
          bodyLarge: const TextStyle(fontSize: 16, height: 1.5),
          bodyMedium: const TextStyle(fontSize: 14, height: 1.45),
          labelLarge: const TextStyle(
              fontSize: 14, height: 1.3, fontWeight: FontWeight.w600),
        ).apply(bodyColor: colors.onSurface, displayColor: colors.onSurface);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      textTheme: textTheme,
      scaffoldBackgroundColor: colors.surface,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: SudokuBorders.hairline,
        space: SudokuSpacing.xs,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(
              const Size.fromHeight(SudokuSizes.minimumTouchTarget)),
          padding: WidgetStateProperty.all(const EdgeInsets.symmetric(
              horizontal: SudokuSpacing.lg, vertical: SudokuSpacing.md)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SudokuRadii.control))),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(
              const Size.fromHeight(SudokuSizes.minimumTouchTarget)),
          padding: WidgetStateProperty.all(const EdgeInsets.symmetric(
              horizontal: SudokuSpacing.lg, vertical: SudokuSpacing.md)),
          side: WidgetStateProperty.resolveWith((states) => BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? colors.outlineVariant
                    : colors.outline,
              )),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SudokuRadii.control))),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(
              const Size.fromHeight(SudokuSizes.minimumTouchTarget)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SudokuRadii.control))),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(const Size(
            SudokuSizes.minimumTouchTarget,
            SudokuSizes.minimumTouchTarget,
          )),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SudokuRadii.control))),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(SudokuRadii.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SudokuRadii.control)),
      ),
      extensions: [
        SudokuSemanticColors(
          selectedCell: colors.primaryContainer,
          selectedCellBorder: colors.primary,
          peerCell: colors.surfaceContainerLow,
          matchingNumberCell: colors.secondaryContainer,
          fixedClue: colors.onSurface,
          playerEntry: colors.primary,
          conflictCell: colors.errorContainer,
          conflictText: colors.error,
          calculatedCandidate: colors.onSurfaceVariant,
          manualNote: colors.tertiary,
          hint: colors.tertiary,
          hintSurface: colors.tertiaryContainer,
        ),
      ],
    );
  }
}
