import 'package:flutter_riverpod/flutter_riverpod.dart';

class GameSettings {
  const GameSettings(
      {this.highlightMistakes = true,
      this.automaticNotes = true,
      this.showCandidates = false,
      this.showNumberPad = true,
      this.developerMode = false,
      this.timerEnabled = true,
      this.soundEffects = true,
      this.hapticFeedback = true,
      this.mistakeLimit});
  final bool highlightMistakes;

  /// Removes entered values from manual notes in peer cells after a placement.
  final bool automaticNotes;

  /// Shows rule-derived candidates in empty cells, separately from manual notes.
  final bool showCandidates;

  /// Keeps the visible 1–9 keypad available during a game.
  final bool showNumberPad;

  /// Shows solving internals only on large desktop windows.
  final bool developerMode;
  final bool timerEnabled;
  final bool soundEffects;
  final bool hapticFeedback;
  final int? mistakeLimit;
  GameSettings copyWith(
          {bool? highlightMistakes,
          bool? automaticNotes,
          bool? showCandidates,
          bool? showNumberPad,
          bool? developerMode,
          bool? timerEnabled,
          bool? soundEffects,
          bool? hapticFeedback,
          int? mistakeLimit,
          bool clearMistakeLimit = false}) =>
      GameSettings(
        highlightMistakes: highlightMistakes ?? this.highlightMistakes,
        automaticNotes: automaticNotes ?? this.automaticNotes,
        showCandidates: showCandidates ?? this.showCandidates,
        showNumberPad: showNumberPad ?? this.showNumberPad,
        developerMode: developerMode ?? this.developerMode,
        timerEnabled: timerEnabled ?? this.timerEnabled,
        soundEffects: soundEffects ?? this.soundEffects,
        hapticFeedback: hapticFeedback ?? this.hapticFeedback,
        mistakeLimit:
            clearMistakeLimit ? null : mistakeLimit ?? this.mistakeLimit,
      );
}

GameSettings initialGameSettings = const GameSettings();
final gameSettingsProvider =
    StateProvider<GameSettings>((ref) => initialGameSettings);
