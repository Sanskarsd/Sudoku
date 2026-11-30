import 'package:flutter_riverpod/flutter_riverpod.dart';

class GameSettings {
  const GameSettings(
      {this.highlightMistakes = true,
      this.automaticNotes = true,
      this.showCandidates = false,
      this.timerEnabled = true,
      this.mistakeLimit});
  final bool highlightMistakes;

  /// Removes entered values from manual notes in peer cells after a placement.
  final bool automaticNotes;

  /// Shows rule-derived candidates in empty cells, separately from manual notes.
  final bool showCandidates;
  final bool timerEnabled;
  final int? mistakeLimit;
  GameSettings copyWith(
          {bool? highlightMistakes,
          bool? automaticNotes,
          bool? showCandidates,
          bool? timerEnabled,
          int? mistakeLimit,
          bool clearMistakeLimit = false}) =>
      GameSettings(
        highlightMistakes: highlightMistakes ?? this.highlightMistakes,
        automaticNotes: automaticNotes ?? this.automaticNotes,
        showCandidates: showCandidates ?? this.showCandidates,
        timerEnabled: timerEnabled ?? this.timerEnabled,
        mistakeLimit:
            clearMistakeLimit ? null : mistakeLimit ?? this.mistakeLimit,
      );
}

GameSettings initialGameSettings = const GameSettings();
final gameSettingsProvider =
    StateProvider<GameSettings>((ref) => initialGameSettings);
