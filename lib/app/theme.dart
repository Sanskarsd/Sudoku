import 'package:flutter/cupertino.dart';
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
  static const defaultAccentColor = Color(0xff80cbc4);

  static ThemeData light({Color seedColor = defaultAccentColor}) => _build(
        ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
        ),
      );

  static ThemeData dark({Color seedColor = defaultAccentColor}) => _build(
        ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ),
      );

  static ThemeData amoled({Color seedColor = defaultAccentColor}) => _build(
        ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ).copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xff0a0a0a),
          surfaceContainer: const Color(0xff111111),
          surfaceContainerHigh: const Color(0xff1a1a1a),
          surfaceContainerHighest: const Color(0xff242424),
          outlineVariant: const Color(0xff343434),
        ),
      );

  static ThemeData _build(ColorScheme colors) {
    final textTheme = Typography.material2021()
        .black
        .copyWith(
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
        )
        .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      textTheme: textTheme,
      scaffoldBackgroundColor: colors.surface,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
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
