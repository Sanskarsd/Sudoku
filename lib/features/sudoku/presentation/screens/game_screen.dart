import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/design_tokens.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/app_components.dart';
import '../../../../data/database/local_database.dart';
import '../../../../data/repositories/sudoku_repository.dart';
import '../../../sudoku/domain/engine/sudoku_generator.dart';
import '../../../sudoku/domain/engine/difficulty_evaluator.dart';
import '../../../sudoku/domain/engine/technique_explainer.dart';
import '../../../sudoku/domain/engine/sudoku_solver.dart';
import '../../../sudoku/domain/models/sudoku_config.dart';
import '../../../sudoku/domain/models/sudoku_puzzle.dart';
import '../../../settings/game_settings.dart';

Map<String, Object?> _generate(Map<String, Object?> args) {
  final config = SudokuConfig.fromMode(SudokuMode.values[args['mode']! as int]);
  final puzzle = const SudokuGenerator(maxAttempts: 12).generatePuzzle(
      config, SudokuDifficulty.values[args['difficulty']! as int],
      randomSeed: args['seed']! as int);
  return {
    'mode': config.mode.index,
    'difficulty': puzzle.difficulty.index,
    'seed': puzzle.seed,
    'solution': puzzle.solution,
    'initial': puzzle.initialBoard,
    'score': puzzle.score,
    'technique': puzzle.hardestTechnique
  };
}

class GameLaunch {
  const GameLaunch(this.puzzle, this.dailyDate);
  final SudokuPuzzle puzzle;
  final String dailyDate;
}

enum _GameMenuAction { restart, save, abandon }

class _GameSnapshot {
  _GameSnapshot.capture(
    List<List<int>> board,
    List<List<Set<int>>> notes,
    this.mistakes,
    this.hints,
  )   : board = board.map(List<int>.of).toList(),
        notes = notes
            .map((row) => row.map((cell) => Set<int>.of(cell)).toList())
            .toList();

  final List<List<int>> board;
  final List<List<Set<int>>> notes;
  final int mistakes;
  final int hints;

  Map<String, Object?> toJson() => {
        'board': board,
        'notes': notes
            .map((row) => row.map((cell) => cell.toList()).toList())
            .toList(),
        'mistakes': mistakes,
        'hints': hints,
      };

  factory _GameSnapshot.fromJson(Map<String, Object?> data) =>
      _GameSnapshot.capture(
        (data['board'] as List)
            .map((row) => (row as List).cast<int>())
            .toList(),
        (data['notes'] as List)
            .map((row) => (row as List)
                .map((cell) => (cell as List).cast<int>().toSet())
                .toList())
            .toList(),
        data['mistakes']! as int,
        data['hints']! as int,
      );
}

class GameScreen extends ConsumerStatefulWidget {
  const GameScreen(
      {super.key, required this.puzzle, this.dailyDate, this.repository})
      : _saved = null;
  const GameScreen.restore(this._saved, {super.key, this.repository})
      : puzzle = null,
        dailyDate = null;
  final SudokuPuzzle? puzzle;
  final Map<String, Object?>? _saved;
  final String? dailyDate;
  final SudokuRepository? repository;
  static Future<SudokuPuzzle> createPuzzle(
    SudokuConfig c,
    SudokuDifficulty d, {
    int? seed,
  }) async {
    final data = await compute(_generate, {
      'mode': c.mode.index,
      'difficulty': d.index,
      'seed': seed ?? DateTime.now().microsecondsSinceEpoch & 0x7fffffff
    });
    return _decodePuzzle(data);
  }

  static SudokuPuzzle _decodePuzzle(Map<String, Object?> m) {
    final c = SudokuConfig.fromMode(SudokuMode.values[m['mode']! as int]);
    return SudokuPuzzle(
        config: c,
        solution: (m['solution'] as List)
            .map((r) => (r as List).cast<int>())
            .toList(),
        initialBoard:
            (m['initial'] as List).map((r) => (r as List).cast<int>()).toList(),
        difficulty: SudokuDifficulty.values[m['difficulty']! as int],
        seed: m['seed']! as int,
        score: m['score']! as int,
        hardestTechnique: m['technique']! as String);
  }

  static Future<Map<String, Object?>?> loadLatest() =>
      SudokuRepository(LocalDatabase.instance).latest();
  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen>
    with WidgetsBindingObserver {
  late SudokuConfig config;
  late List<List<int>> initial, solution, board;
  late List<List<Set<int>>> notes;
  late SudokuDifficulty difficulty;
  int? selected;
  int mistakes = 0, hints = 0, elapsed = 0;
  String developerOperation = 'Game initialized';
  final developerEvents = <String>[];
  bool noteMode = false,
      paused = false,
      finished = false,
      gameOver = false,
      lifecycleActive = true;
  bool gestureHintVisible = false;
  Timer? gestureHintTimer;
  int? gameId;
  String? dailyDate;
  int? puzzleSeed;
  String? gameOutcome;
  bool resultRecording = false;
  bool exitDialogOpen = false;
  bool controlDialogOpen = false;
  bool redirectingToSavedDaily = false;
  bool persistenceErrorVisible = false;
  Future<void> saveTail = Future<void>.value();
  final undoStack = <_GameSnapshot>[];
  final redoStack = <_GameSnapshot>[];
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    if (gameOutcome == null && finished && gameOver) {
      unawaited(_recordLoss());
    } else if (gameOutcome == null && finished && _isComplete()) {
      unawaited(_completeGame());
    } else if (gameOutcome == null) {
      unawaited(_saveWithFeedback());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    lifecycleActive = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _stopTimer();
      if (gameOutcome == null && !resultRecording) {
        unawaited(_saveWithFeedback());
      }
    } else if (state == AppLifecycleState.resumed) {
      _startTimer();
    }
    if (mounted) setState(() {});
  }

  void _init() {
    final saved = widget._saved;
    if (saved != null) {
      config = SudokuConfig.fromMode(SudokuMode.values[saved['mode']! as int]);
      difficulty = SudokuDifficulty.values[saved['difficulty']! as int];
      initial = (saved['initial'] as List)
          .map((r) => (r as List).cast<int>())
          .toList();
      solution = (saved['solution'] as List)
          .map((r) => (r as List).cast<int>())
          .toList();
      board =
          (saved['board'] as List).map((r) => (r as List).cast<int>()).toList();
      elapsed = saved['elapsed']! as int;
      mistakes = saved['mistakes']! as int;
      hints = saved['hints']! as int;
      gameOutcome = saved['outcome'] as String?;
      gameOver = (saved['gameOver'] as bool? ?? false) || gameOutcome == 'lost';
      final wasFinished = saved['finished'] as bool? ?? false;
      finished =
          gameOutcome != null || gameOver || (wasFinished && _isComplete());
      paused = saved['paused'] as bool? ?? false;
      noteMode = saved['noteMode'] as bool? ?? false;
      final restoredSelection = saved['selected'] as int?;
      selected = restoredSelection != null &&
              restoredSelection >= 0 &&
              restoredSelection < config.size * config.size
          ? restoredSelection
          : null;
      gameId = saved['_gameId'] as int?;
      dailyDate = saved['dailyDate'] as String?;
      puzzleSeed = saved['seed'] as int?;
      notes = List.generate(
          config.size,
          (r) => List.generate(
              config.size,
              (c) => ((saved['notes'] as List?)?[r] as List?)?[c] is List
                  ? (((saved['notes'] as List)[r] as List)[c] as List)
                      .cast<int>()
                      .toSet()
                  : <int>{}));
      undoStack.addAll(_decodeHistory(saved['undo']));
      redoStack.addAll(_decodeHistory(saved['redo']));
    } else {
      final p = widget.puzzle!;
      config = p.config;
      difficulty = p.difficulty;
      initial = p.initialBoard.map(List<int>.of).toList();
      solution = p.solution.map(List<int>.of).toList();
      board = p.newCurrentBoard();
      dailyDate = widget.dailyDate;
      puzzleSeed = p.seed;
      notes = List.generate(
          config.size, (_) => List.generate(config.size, (_) => <int>{}));
    }
    _recordDeveloperEvent('GAME_READY ${config.label} ${difficulty.name}');
    _startTimer();
  }

  void _recordDeveloperEvent(String message) {
    developerOperation = message;
    developerEvents.insert(0, '${_time()}  $message');
    if (developerEvents.length > 30) developerEvents.removeLast();
  }

  void _startTimer() {
    if (finished ||
        gameOutcome != null ||
        paused ||
        resultRecording ||
        !lifecycleActive ||
        !ref.read(gameSettingsProvider).timerEnabled) {
      return;
    }
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          !paused &&
          lifecycleActive &&
          !finished &&
          !resultRecording) {
        setState(() => elapsed++);
        unawaited(_saveWithFeedback());
      }
    });
  }

  void _stopTimer() {
    timer?.cancel();
    timer = null;
  }

  _GameSnapshot _snapshot() =>
      _GameSnapshot.capture(board, notes, mistakes, hints);

  List<_GameSnapshot> _decodeHistory(Object? encoded) {
    if (encoded == null) return <_GameSnapshot>[];
    final history = (encoded as List)
        .map((entry) =>
            _GameSnapshot.fromJson(Map<String, Object?>.from(entry as Map)))
        .toList();
    return history.where((snapshot) {
      if (snapshot.board.length != config.size ||
          snapshot.board.any((row) => row.length != config.size) ||
          snapshot.notes.length != config.size ||
          snapshot.notes.any((row) => row.length != config.size) ||
          !SudokuSolver(config).isValid(snapshot.board)) {
        return false;
      }
      for (var r = 0; r < config.size; r++) {
        for (var c = 0; c < config.size; c++) {
          if (initial[r][c] != 0 && snapshot.board[r][c] != initial[r][c]) {
            return false;
          }
        }
      }
      return true;
    }).toList();
  }

  void _recordUndo(_GameSnapshot snapshot) {
    undoStack.add(snapshot);
    redoStack.clear();
    unawaited(_saveWithFeedback());
  }

  bool _snapshotDiffers(_GameSnapshot before) {
    if (mistakes != before.mistakes || hints != before.hints) return true;
    for (var r = 0; r < config.size; r++) {
      for (var c = 0; c < config.size; c++) {
        if (board[r][c] != before.board[r][c] ||
            !setEquals(notes[r][c], before.notes[r][c])) {
          return true;
        }
      }
    }
    return false;
  }

  Map<String, Object?> _serialize() => {
        'mode': config.mode.index,
        'difficulty': difficulty.index,
        'initial': initial,
        'solution': solution,
        'board': board,
        'notes': notes.map((r) => r.map((s) => s.toList()).toList()).toList(),
        'undo': undoStack.map((snapshot) => snapshot.toJson()).toList(),
        'redo': redoStack.map((snapshot) => snapshot.toJson()).toList(),
        'elapsed': elapsed,
        'mistakes': mistakes,
        'hints': hints,
        'finished': finished,
        'gameOver': gameOver,
        'outcome': gameOutcome,
        'paused': paused,
        'noteMode': noteMode,
        'selected': selected,
        'dailyDate': dailyDate,
        'seed': puzzleSeed,
      };
  SudokuRepository get _repository =>
      widget.repository ?? SudokuRepository(LocalDatabase.instance);

  Future<void> _save() {
    if (gameOutcome != null || redirectingToSavedDaily) {
      return Future<void>.value();
    }
    final payload = _serialize();
    final operation = saveTail.then((_) async {
      if (gameOutcome != null) return;
      gameId = await _repository.save(payload, id: gameId);
    });
    saveTail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _saveWithFeedback() async {
    try {
      await _save();
      persistenceErrorVisible = false;
    } catch (error, stackTrace) {
      final date = dailyDate;
      if (date != null) {
        try {
          final existing = await _repository.activeDailyGame(date);
          if (existing != null && existing['_gameId'] != gameId && mounted) {
            redirectingToSavedDaily = true;
            context.go('/game', extra: existing);
            return;
          }
        } catch (lookupError, lookupStackTrace) {
          _reportPersistenceError(lookupError, lookupStackTrace);
          return;
        }
      }
      _reportPersistenceError(error, stackTrace);
    }
  }

  void _reportPersistenceError(Object error, StackTrace stackTrace) {
    if (mounted) {
      if (persistenceErrorVisible) return;
      persistenceErrorVisible = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save game: $error')),
      );
    } else {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Sudoku game persistence',
      ));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    gestureHintTimer?.cancel();
    if (gameOutcome == null && !resultRecording && !redirectingToSavedDaily) {
      unawaited(_save().catchError((Object error, StackTrace stackTrace) {
        _reportPersistenceError(error, stackTrace);
      }));
    }
    super.dispose();
  }

  void _enter(int value) {
    if (!_canEdit) return;
    if (selected == null) return;
    final r = selected! ~/ config.size, c = selected! % config.size;
    if (initial[r][c] != 0) return;
    if (noteMode && board[r][c] != 0) return;
    if (noteMode &&
        !notes[r][c].contains(value) &&
        !SudokuSolver(config).candidates(board, r, c).contains(value)) {
      _showMessage('That number is not a legal candidate for this cell.');
      return;
    }
    if (!noteMode && !SudokuSolver(config).isAllowed(board, r, c, value)) {
      _showMessage(_entryConflictReason(r, c, value));
      return;
    }

    if (!noteMode && board[r][c] == value) return;

    _feedback();

    final before = _snapshot();
    setState(() {
      if (noteMode) {
        if (notes[r][c].contains(value)) {
          notes[r][c].remove(value);
        } else {
          notes[r][c].add(value);
        }
      } else {
        board[r][c] = value;
        if (value != solution[r][c]) mistakes++;
        notes[r][c].clear();
        if (ref.read(gameSettingsProvider).automaticNotes) {
          for (var i = 0; i < config.size; i++) {
            if (initial[r][i] == 0 && board[r][i] == 0) {
              notes[r][i].remove(value);
            }
            if (initial[i][c] == 0 && board[i][c] == 0) {
              notes[i][c].remove(value);
            }
          }
          if (config.hasBoxes) {
            final rowStart = r ~/ config.boxRows * config.boxRows;
            final columnStart = c ~/ config.boxColumns * config.boxColumns;
            for (var row = rowStart; row < rowStart + config.boxRows; row++) {
              for (var column = columnStart;
                  column < columnStart + config.boxColumns;
                  column++) {
                if (initial[row][column] == 0 && board[row][column] == 0) {
                  notes[row][column].remove(value);
                }
              }
            }
          }
        }
        final limit = ref.read(gameSettingsProvider).mistakeLimit;
        if (limit != null && mistakes >= limit) {
          gameOver = true;
          finished = true;
          _stopTimer();
        } else if (_isComplete()) {
          finished = true;
          _stopTimer();
        }
      }
      final cell = 'R${r + 1}C${c + 1}';
      _recordDeveloperEvent(noteMode
          ? 'NOTE_TOGGLED $value at $cell'
          : 'PLACED $value at $cell (${value == solution[r][c] ? 'correct' : 'mistake'})');
      if (_snapshotDiffers(before)) _recordUndo(before);
    });
    if (gameOver) {
      unawaited(_recordLoss());
    } else if (finished) {
      unawaited(_completeGame());
    }
  }

  bool get _canEdit =>
      gameOutcome == null &&
      !paused &&
      !finished &&
      !gameOver &&
      !resultRecording;
  bool get _activeGame => gameOutcome == null && !finished && !gameOver;

  Future<void> _requestExit() async {
    if (resultRecording || controlDialogOpen) return;
    if (!_activeGame) {
      context.go('/');
      return;
    }
    if (exitDialogOpen) return;
    exitDialogOpen = true;
    try {
      final saveAndExit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Leave this game?'),
          content: const Text(
              'Resume to keep playing, or save and exit to continue later.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Resume'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save and Exit'),
            ),
          ],
        ),
      );
      if (saveAndExit != true || !mounted) return;
      try {
        await _save();
      } catch (error, stackTrace) {
        _reportPersistenceError(error, stackTrace);
        return;
      }
      if (mounted) context.go('/');
    } finally {
      exitDialogOpen = false;
    }
  }

  Future<void> _restartPuzzle({bool confirm = true}) async {
    if (resultRecording || controlDialogOpen) return;
    controlDialogOpen = true;
    try {
      final confirmed = confirm
          ? await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Restart this puzzle?'),
                content: const Text(
                    'Your entries, notes, elapsed time, mistakes, and hints will be reset.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Restart'),
                  ),
                ],
              ),
            )
          : true;
      if (confirmed != true || !mounted || resultRecording) return;

      final createNewIdentity = gameOutcome != null || finished || gameOver;
      _stopTimer();
      setState(() {
        board = initial.map(List<int>.of).toList();
        notes = List.generate(
            config.size, (_) => List.generate(config.size, (_) => <int>{}));
        undoStack.clear();
        redoStack.clear();
        selected = null;
        noteMode = false;
        paused = false;
        finished = false;
        gameOver = false;
        gameOutcome = null;
        mistakes = 0;
        hints = 0;
        elapsed = 0;
        if (createNewIdentity) {
          gameId = null;
          // Replaying a terminal daily puzzle starts a regular game session.
          dailyDate = null;
        }
      });
      _startTimer();
      await _saveWithFeedback();
    } finally {
      controlDialogOpen = false;
    }
  }

  Future<void> _confirmAbandon() async {
    if (!_activeGame || resultRecording || controlDialogOpen) return;
    controlDialogOpen = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Abandon this game?'),
          content: const Text(
              'This session will end and cannot be resumed. It will not be recorded as a win.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep Playing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Abandon Game'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) await _recordAbandonment();
    } finally {
      controlDialogOpen = false;
    }
  }

  Future<void> _recordAbandonment() async {
    if (!_activeGame || resultRecording) return;
    final wasPaused = paused;
    resultRecording = true;
    setState(() => paused = true);
    _stopTimer();
    try {
      await _save();
      final id = gameId;
      if (id == null) {
        throw StateError('The game was not saved before abandonment.');
      }
      final recorded = await _repository.recordAbandonment(
        gameId: id,
        seconds: elapsed,
        hints: hints,
        mistakes: mistakes,
        dailyDate: dailyDate,
        payload: {
          ..._serialize(),
          'finished': true,
          'outcome': 'abandoned',
        },
      );
      final outcome =
          recorded ? 'abandoned' : await _repository.gameOutcome(id);
      if (outcome == null) {
        throw StateError('The game outcome could not be confirmed.');
      }
      _stopTimer();
      if (mounted) {
        setState(() {
          gameOutcome = outcome;
          finished = true;
          gameOver = false;
          paused = true;
        });
        context.go('/');
      }
    } catch (error, stackTrace) {
      if (mounted) {
        setState(() => paused = wasPaused);
      }
      _reportPersistenceError(error, stackTrace);
    } finally {
      resultRecording = false;
      if (mounted && !wasPaused && gameOutcome == null && !finished) {
        _startTimer();
      }
    }
  }

  String _entryConflictReason(int row, int column, int value) {
    for (var c = 0; c < config.size; c++) {
      if (c != column && board[row][c] == value) {
        return 'That number already appears in this row.';
      }
    }
    for (var r = 0; r < config.size; r++) {
      if (r != row && board[r][column] == value) {
        return 'That number already appears in this column.';
      }
    }
    if (config.hasBoxes) {
      final rowStart = row ~/ config.boxRows * config.boxRows;
      final columnStart = column ~/ config.boxColumns * config.boxColumns;
      for (var r = rowStart; r < rowStart + config.boxRows; r++) {
        for (var c = columnStart; c < columnStart + config.boxColumns; c++) {
          if ((r != row || c != column) && board[r][c] == value) {
            return 'That number already appears in this subgrid.';
          }
        }
      }
    }
    return 'That number conflicts with the Sudoku rules.';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _completeGame() async {
    if (gameOutcome != null || resultRecording || gameOver || !_isComplete()) {
      return;
    }
    resultRecording = true;
    try {
      await _save();
      final id = gameId;
      if (id == null) {
        throw StateError('The game was not saved before winning.');
      }
      final recorded = await _repository.recordCompletion(
        gameId: id,
        seconds: elapsed,
        mode: config.mode.index,
        difficulty: difficulty.index,
        hints: hints,
        mistakes: mistakes,
        dailyDate: dailyDate,
        payload: {..._serialize(), 'outcome': 'won'},
      );
      final outcome = recorded ? 'won' : await _repository.gameOutcome(id);
      if (outcome == null) {
        throw StateError('The game result could not be confirmed.');
      }
      gameOutcome = outcome;
      if (outcome == 'won') {
        // Release the result-recording guard before the results UI offers
        // actions such as restarting this same puzzle.
        resultRecording = false;
        await _showWin();
      } else {
        _showMessage('This game already has a recorded loss.');
      }
    } catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    } finally {
      resultRecording = false;
    }
  }

  Future<void> _recordLoss() async {
    if (gameOutcome != null || resultRecording || !gameOver) return;
    resultRecording = true;
    try {
      await _save();
      final id = gameId;
      if (id == null) throw StateError('The game was not saved before loss.');
      final recorded = await _repository.recordLoss(
        gameId: id,
        seconds: elapsed,
        hints: hints,
        mistakes: mistakes,
        dailyDate: dailyDate,
        payload: {..._serialize(), 'outcome': 'lost'},
      );
      final outcome = recorded ? 'lost' : await _repository.gameOutcome(id);
      if (outcome == null) {
        throw StateError('The game result could not be confirmed.');
      }
      gameOutcome = outcome;
      if (outcome == 'won') {
        _showMessage('This game already has a recorded win.');
      }
    } catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    } finally {
      resultRecording = false;
      await _showGameOver();
    }
  }

  Future<void> _showGameOver() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ResultDialog(
        won: false,
        configLabel: config.label,
        difficultyLabel: _title(difficulty.name),
        time: ref.read(gameSettingsProvider).timerEnabled
            ? _time()
            : 'Not tracked',
        hints: hints,
        mistakes: mistakes,
        message: 'You reached the $mistakes mistake limit.',
        onPlayAgain: () {
          Navigator.pop(context);
          unawaited(_restartPuzzle(confirm: false));
        },
        onHome: () {
          Navigator.pop(context);
          if (mounted) context.go('/');
        },
        onStatistics: () {
          Navigator.pop(context);
          if (mounted) context.go('/statistics');
        },
      ),
    );
  }

  bool _isComplete() =>
      board.every((r) => r.every((v) => v != 0)) && _matches();
  bool _matches() {
    for (var r = 0; r < config.size; r++) {
      for (var c = 0; c < config.size; c++) {
        if (board[r][c] != solution[r][c]) return false;
      }
    }
    return true;
  }

  void _restoreSnapshot(_GameSnapshot snapshot) {
    board = snapshot.board.map(List<int>.of).toList();
    notes = snapshot.notes
        .map((row) => row.map((cell) => Set<int>.of(cell)).toList())
        .toList();
    mistakes = snapshot.mistakes;
    hints = snapshot.hints;
  }

  void _undo() {
    if (!_canEdit || undoStack.isEmpty) return;
    setState(() {
      redoStack.add(_snapshot());
      _restoreSnapshot(undoStack.removeLast());
      _recordDeveloperEvent('UNDO board snapshot restored');
    });
    unawaited(_saveWithFeedback());
  }

  void _redo() {
    if (!_canEdit || redoStack.isEmpty) return;
    setState(() {
      undoStack.add(_snapshot());
      _restoreSnapshot(redoStack.removeLast());
      _recordDeveloperEvent('REDO board snapshot restored');
    });
    unawaited(_saveWithFeedback());
  }

  void _clear() {
    if (!_canEdit || selected == null) return;
    final r = selected! ~/ config.size, c = selected! % config.size;
    if (initial[r][c] != 0) return;
    if (board[r][c] == 0 && notes[r][c].isEmpty) return;
    final before = _snapshot();
    setState(() {
      board[r][c] = 0;
      notes[r][c].clear();
      _recordDeveloperEvent('CLEARED R${r + 1}C${c + 1}');
      if (_snapshotDiffers(before)) _recordUndo(before);
    });
  }

  void _hintSelected() {
    if (selected == null) {
      _showMessage('Select an empty cell for a cell-specific hint.');
      return;
    }
    if (!_canEdit) {
      _showMessage('Hints are unavailable while the game is paused or over.');
      return;
    }
    final row = selected! ~/ config.size, column = selected! % config.size;
    if (initial[row][column] != 0) {
      _showMessage('That cell is a fixed clue.');
      return;
    }
    if (board[row][column] != 0) {
      _showMessage('That cell already has a value.');
      return;
    }
    final evaluation = DifficultyEvaluator(config).evaluate(board);
    for (var index = 0; index < evaluation.techniques.length; index++) {
      final step = evaluation.techniques[index];
      final placement = step.placement;
      if (placement != null &&
          placement.$1 == row &&
          placement.$2 == column &&
          SudokuSolver(config).isAllowed(board, row, column, placement.$3)) {
        _applyHint(
          row,
          column,
          placement.$3,
          evaluation.techniques.take(index + 1).toList(growable: false),
        );
        return;
      }
    }
    _showMessage(
        'No direct logical placement is currently available for R${row + 1}C${column + 1}. Use Next logical step to see another cell.');
  }

  void _hintNext() {
    if (!_canEdit) {
      _showMessage('Hints are unavailable while the game is paused or over.');
      return;
    }
    final evaluation = DifficultyEvaluator(config).evaluate(board);
    for (var index = 0; index < evaluation.techniques.length; index++) {
      final step = evaluation.techniques[index];
      final placement = step.placement;
      if (placement != null &&
          board[placement.$1][placement.$2] == 0 &&
          initial[placement.$1][placement.$2] == 0 &&
          SudokuSolver(config)
              .isAllowed(board, placement.$1, placement.$2, placement.$3)) {
        final row = placement.$1, column = placement.$2;
        _applyHint(
          row,
          column,
          placement.$3,
          evaluation.techniques.take(index + 1).toList(growable: false),
        );
        return;
      }
    }
    _showMessage(
        'No logical placement is available with the supported techniques. Use Solution reveal to show a stored answer.');
  }

  void _solutionReveal() {
    if (!_canEdit) {
      _showMessage(
          'Solution reveal is unavailable while the game is paused or over.');
      return;
    }
    int? row;
    int? column;
    if (selected != null) {
      row = selected! ~/ config.size;
      column = selected! % config.size;
      if (initial[row][column] != 0) {
        _showMessage('That cell is a fixed clue.');
        return;
      }
      if (board[row][column] != 0) {
        _showMessage('That cell already has a value.');
        return;
      }
    } else {
      final solver = SudokuSolver(config);
      for (var r = 0; r < config.size && row == null; r++) {
        for (var c = 0; c < config.size; c++) {
          if (board[r][c] == 0 &&
              initial[r][c] == 0 &&
              solver.isAllowed(board, r, c, solution[r][c])) {
            row = r;
            column = c;
            break;
          }
        }
      }
    }
    if (row == null || column == null) {
      _showMessage(
          'No rule-valid empty solution cell can be revealed. Clear or correct conflicting entries first.');
      return;
    }
    final value = solution[row][column];
    if (!SudokuSolver(config).isAllowed(board, row, column, value)) {
      _showMessage(
          'The stored answer conflicts with an existing entry. Clear or correct the conflicting entry first.');
      return;
    }
    final cell = 'R${row + 1}C${column + 1}';
    _applyHint(
      row,
      column,
      value,
      const [],
      reveal: TechniqueExplanation(
        technique: 'Solution reveal',
        target: 'Target: $cell',
        candidateReferences: [
          '$cell legal candidates: ${SudokuSolver(config).candidates(board, row, column).join(', ')}'
        ],
        reasoning: const [
          'This value is read from the stored completed solution.',
          'It is not a logical deduction from the visible candidates.'
        ],
        deduction: 'Reveal $value in $cell from the stored solution.',
      ),
    );
  }

  Future<void> _showLogicalExplanation(List<TechniqueStep> steps) async {
    final explanations = steps
        .map((step) => TechniqueExplanation.fromStep(step, config))
        .toList(growable: false);
    final hasIntermediatePlacement = steps.length > 1 &&
        steps.take(steps.length - 1).any((step) => step.placement != null);
    await _showExplanationSheet(
      title: 'Logical hint explanation',
      note: hasIntermediatePlacement
          ? 'Steps are shown in solver order. The app enters only the final target cell; earlier placements explain the logical path.'
          : null,
      explanations: explanations,
    );
  }

  Future<void> _showExplanationSheet({
    required String title,
    required List<TechniqueExplanation> explanations,
    String? note,
  }) async {
    if (!mounted) return;
    await showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: SudokuSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Close explanation',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: SudokuSpacing.md),
                child: Text(note, style: Theme.of(context).textTheme.bodySmall),
              ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: SudokuSpacing.lg),
                itemCount: explanations.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final explanation = explanations[index];
                  return AppCard(
                    padding: const EdgeInsets.all(SudokuSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(explanation.technique,
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(explanation.target),
                        if (explanation.candidateReferences.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text('Relevant candidates',
                              style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: explanation.candidateReferences
                                .map((reference) => Chip(
                                      label: Text(reference),
                                      visualDensity: VisualDensity.compact,
                                    ))
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text('Reasoning',
                            style: Theme.of(context).textTheme.labelLarge),
                        for (var i = 0; i < explanation.reasoning.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child:
                                Text('${i + 1}. ${explanation.reasoning[i]}'),
                          ),
                        const SizedBox(height: 12),
                        Text('Deduction',
                            style: Theme.of(context).textTheme.labelLarge),
                        Text(explanation.deduction),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showHintThenComplete(
      List<TechniqueStep> steps, bool shouldComplete) async {
    await _showLogicalExplanation(steps);
    if (shouldComplete && mounted) await _completeGame();
  }

  Future<void> _showRevealThenComplete(
      TechniqueExplanation explanation, bool shouldComplete) async {
    await _showExplanationSheet(
      title: 'Solution reveal explanation',
      explanations: [explanation],
    );
    if (shouldComplete && mounted) await _completeGame();
  }

  void _applyHint(
      int row, int column, int value, List<TechniqueStep> reasoningSteps,
      {TechniqueExplanation? reveal}) {
    if (!_canEdit || board[row][column] != 0 || initial[row][column] != 0) {
      return;
    }
    if (!SudokuSolver(config).isAllowed(board, row, column, value)) {
      _showMessage('That hint would conflict with the current board.');
      return;
    }
    final before = _snapshot();
    late final bool completed;
    setState(() {
      hints++;
      board[row][column] = value;
      notes[row][column].clear();
      _recordDeveloperEvent('HINT_PLACED $value at R${row + 1}C${column + 1}');
      completed = _isComplete();
      if (completed) {
        finished = true;
      }
      if (_snapshotDiffers(before)) _recordUndo(before);
    });
    if (completed) _stopTimer();
    if (reveal != null) {
      unawaited(_showRevealThenComplete(reveal, completed));
    } else {
      unawaited(_showHintThenComplete(reasoningSteps, completed));
    }
  }

  Future<void> _showWin() async {
    if (!mounted) return;
    var personalBest = false;
    try {
      final persisted = await _repository.progressSnapshot();
      final overall = persisted['overall']! as Map<String, Object?>;
      final bestSeconds = overall['best_seconds'] as int?;
      personalBest =
          elapsed > 0 && bestSeconds != null && bestSeconds == elapsed;
    } catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ResultDialog(
        won: true,
        configLabel: config.label,
        difficultyLabel: _title(difficulty.name),
        time: ref.read(gameSettingsProvider).timerEnabled
            ? _time()
            : 'Not tracked',
        hints: hints,
        mistakes: mistakes,
        personalBest: personalBest,
        message: 'Puzzle complete. Your result has been saved.',
        onPlayAgain: () {
          Navigator.pop(context);
          unawaited(_restartPuzzle(confirm: false));
        },
        onHome: () {
          Navigator.pop(context);
          if (mounted) context.go('/');
        },
        onStatistics: () {
          Navigator.pop(context);
          if (mounted) context.go('/statistics');
        },
      ),
    );
  }

  static String _title(String value) =>
      '${value[0].toUpperCase()}${value.substring(1)}';

  String _time() =>
      '${(elapsed ~/ 60).toString().padLeft(2, '0')}:${(elapsed % 60).toString().padLeft(2, '0')}';

  void _togglePause() {
    if (!_activeGame || resultRecording) return;
    setState(() {
      paused = !paused;
      _recordDeveloperEvent(paused ? 'GAME_PAUSED' : 'GAME_RESUMED');
    });
    if (paused) {
      _stopTimer();
    } else {
      _startTimer();
    }
    unawaited(_saveWithFeedback());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_activeGame,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeGame) unawaited(_requestExit());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => unawaited(_requestExit())),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(config.label),
              Text(
                '${difficulty.name[0].toUpperCase()}${difficulty.name.substring(1)} difficulty',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          actions: [
            _timerChip(context),
            IconButton(
              key: const ValueKey('pause-resume'),
              tooltip: paused ? 'Resume' : 'Pause',
              onPressed: !_activeGame || resultRecording ? null : _togglePause,
              icon:
                  Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
            ),
            PopupMenuButton<_GameMenuAction>(
              tooltip: 'Game options',
              onSelected: (action) {
                if (action == _GameMenuAction.restart) {
                  unawaited(_restartPuzzle());
                } else if (action == _GameMenuAction.save) {
                  unawaited(_saveWithFeedback());
                } else {
                  unawaited(_confirmAbandon());
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: _GameMenuAction.restart,
                  child: ListTile(
                    leading: Icon(Icons.refresh_rounded),
                    title: Text('Restart puzzle'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: _GameMenuAction.save,
                  child: ListTile(
                    leading: Icon(Icons.save_outlined),
                    title: Text('Save game'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (_activeGame)
                  const PopupMenuItem(
                    value: _GameMenuAction.abandon,
                    child: ListTile(
                      leading: Icon(Icons.exit_to_app_rounded),
                      title: Text('Abandon game'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final normalWidth = (constraints.maxWidth - SudokuSpacing.lg * 2)
                  .clamp(0.0, SudokuSizes.maximumContentWidth)
                  .toDouble();
              final showDeveloper = _showDeveloperPanel(context);
              final workspaceWidth =
                  constraints.maxWidth - SudokuSpacing.lg * 2;
              final railWidth = math.min(420.0, workspaceWidth * .32);
              final mainWidth = workspaceWidth - railWidth - SudokuSpacing.lg;
              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  SudokuSpacing.lg,
                  SudokuSpacing.md,
                  SudokuSpacing.lg,
                  SudokuSpacing.sm,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: showDeveloper
                      ? SizedBox(
                          width: workspaceWidth,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                  width: mainWidth,
                                  child: _gameColumn(context, mainWidth)),
                              const SizedBox(width: SudokuSpacing.lg),
                              SizedBox(
                                  width: railWidth,
                                  child: _developerPanel(context)),
                            ],
                          ),
                        )
                      : ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: normalWidth),
                          child: _gameColumn(context, normalWidth),
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _timerChip(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = ref.watch(gameSettingsProvider).timerEnabled;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SudokuSpacing.md,
        vertical: SudokuSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(SudokuRadii.circular),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: SudokuSpacing.xs),
          Text(
            enabled ? _time() : 'Off',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
      ),
    );
  }

  Widget _gameColumn(BuildContext context, double contentWidth) => Column(
        children: [
          _statusPanel(context),
          const SizedBox(height: SudokuSpacing.sm),
          Flexible(
            fit: FlexFit.loose,
            child: LayoutBuilder(
              builder: (context, boardConstraints) {
                final boardSide = math.min(
                  contentWidth,
                  boardConstraints.maxHeight,
                );
                return Align(
                  alignment: Alignment.center,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: SizedBox.square(
                    dimension: boardSide,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius:
                            BorderRadius.circular(SudokuRadii.compact),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                          width: SudokuBorders.regular,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(SudokuSizes.boardGutter),
                        child: paused ? _pausedBoard(context) : _board(),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          _actionToolbar(context),
          const SizedBox(height: SudokuSpacing.sm),
          if (ref.watch(gameSettingsProvider).showNumberPad)
            AppCard(
              padding: const EdgeInsets.all(SudokuSpacing.sm),
              child: _keypad(context),
            )
          else
            _gestureEntry(context),
        ],
      );

  Widget _statusPanel(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: SudokuSpacing.lg,
          vertical: SudokuSpacing.sm,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _statusValue(context, Icons.error_outline, 'Mistakes', mistakes),
            Container(
              width: SudokuBorders.hairline,
              height: 30,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            _statusValue(context, Icons.lightbulb_outline, 'Hints', hints),
          ],
        ),
      );

  bool _showDeveloperPanel(BuildContext context) {
    final desktop = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    return desktop &&
        MediaQuery.sizeOf(context).width >= 900 &&
        ref.watch(gameSettingsProvider).developerMode;
  }

  Widget _developerPanel(BuildContext context) {
    final filled =
        board.expand((row) => row).where((value) => value != 0).length;
    final selectedLabel = selected == null
        ? 'none'
        : 'R${selected! ~/ config.size + 1}C${selected! % config.size + 1}';
    final candidates = selected == null ||
            board[selected! ~/ config.size][selected! % config.size] != 0
        ? const <int>[]
        : SudokuSolver(config).candidates(
            board, selected! ~/ config.size, selected! % config.size);
    final phase = paused
        ? 'paused'
        : finished
            ? 'complete'
            : selected == null
                ? 'waiting for cell selection'
                : 'ready for input';
    final noteCount = notes
        .expand((row) => row)
        .fold<int>(0, (total, cell) => total + cell.length);
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      color: scheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.terminal_rounded,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: SudokuSpacing.sm),
              Text('Developer mode',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text(phase, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: SudokuSpacing.sm),
          Text('LIVE OPERATION',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    letterSpacing: 1.2,
                  )),
          const SizedBox(height: SudokuSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(SudokuSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(SudokuRadii.control),
            ),
            child: Text(developerOperation,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
          const SizedBox(height: SudokuSpacing.md),
          Wrap(
            spacing: SudokuSpacing.md,
            runSpacing: SudokuSpacing.sm,
            children: [
              _devValue(
                  context, 'Filled', '$filled/${config.size * config.size}'),
              _devValue(context, 'Selected', selectedLabel),
              _devValue(context, 'Legal values',
                  candidates.isEmpty ? '—' : '{${candidates.join(', ')}}'),
              _devValue(context, 'Notes', '$noteCount'),
              _devValue(context, 'Undo / redo',
                  '${undoStack.length} / ${redoStack.length}'),
            ],
          ),
          const SizedBox(height: SudokuSpacing.md),
          Text('EVENT STREAM',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    letterSpacing: 1.2,
                  )),
          const SizedBox(height: SudokuSpacing.xs),
          SizedBox(
            height: 220,
            child: developerEvents.isEmpty
                ? const Text('Waiting for runtime events…')
                : ListView.separated(
                    itemCount: developerEvents.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: SudokuSpacing.xs),
                      child: Text(developerEvents[index],
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 11)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _devValue(BuildContext context, String label, String value) =>
      SizedBox(
        width: 112,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            Text(value, overflow: TextOverflow.ellipsis),
          ],
        ),
      );

  Widget _statusValue(
    BuildContext context,
    IconData icon,
    String label,
    int value,
  ) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: SudokuSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelSmall),
              Text('$value', style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ],
      );

  Widget _pausedBoard(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pause_circle_outline_rounded,
                size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: SudokuSpacing.sm),
            Text('Game paused', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: SudokuSpacing.md),
            FilledButton.tonalIcon(
              onPressed: _togglePause,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Resume'),
            ),
          ],
        ),
      );

  Widget _actionToolbar(BuildContext context) => Column(
        children: [
          AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: SudokuSpacing.sm,
              vertical: SudokuSpacing.xs,
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: SudokuSpacing.xs,
              children: [
                IconButton.filledTonal(
                  key: const ValueKey('undo'),
                  tooltip: 'Undo',
                  onPressed: !_canEdit || undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo_rounded),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('redo'),
                  tooltip: 'Redo',
                  onPressed: !_canEdit || redoStack.isEmpty ? null : _redo,
                  icon: const Icon(Icons.redo_rounded),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('clear-cell'),
                  tooltip: 'Erase cell',
                  onPressed: _canEdit ? _clear : null,
                  icon: const Icon(Icons.backspace_outlined),
                ),
                FilterChip(
                  key: const ValueKey('note-mode'),
                  avatar: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Notes'),
                  selected: noteMode,
                  onSelected: _canEdit
                      ? (value) {
                          setState(() => noteMode = value);
                          unawaited(_saveWithFeedback());
                        }
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: SudokuSpacing.xs,
            runSpacing: SudokuSpacing.xs,
            children: [
              AppOutlinedButton(
                key: const ValueKey('hint-selected'),
                onPressed: _canEdit ? _hintSelected : null,
                icon: Icons.lightbulb_outline_rounded,
                child: const Text('Cell hint'),
              ),
              AppOutlinedButton(
                key: const ValueKey('hint-next'),
                onPressed: _canEdit ? _hintNext : null,
                icon: Icons.tips_and_updates_outlined,
                child: const Text('Next step'),
              ),
              AppOutlinedButton(
                key: const ValueKey('hint-reveal'),
                onPressed: _canEdit ? _solutionReveal : null,
                icon: Icons.visibility_outlined,
                child: const Text('Reveal'),
              ),
            ],
          ),
        ],
      );
  Widget _board() => Column(
      children: List.generate(
          config.size,
          (r) => Expanded(
              child: Row(
                  children: List.generate(
                      config.size, (c) => Expanded(child: _cell(r, c)))))));

  void _selectCell(int row, int column) {
    if (!_canEdit) return;
    _feedback();
    final hiddenPad = !ref.read(gameSettingsProvider).showNumberPad;
    final isEmpty = initial[row][column] == 0 && board[row][column] == 0;
    final candidates = isEmpty
        ? SudokuSolver(config).candidates(board, row, column)
        : const <int>[];
    setState(() {
      selected = row * config.size + column;
      gestureHintVisible = hiddenPad && isEmpty;
      _recordDeveloperEvent(
          'CELL_SELECTED R${row + 1}C${column + 1} candidates=${candidates.isEmpty ? '—' : '{${candidates.join(', ')}}'}');
    });
    gestureHintTimer?.cancel();
    if (hiddenPad && isEmpty) {
      gestureHintTimer = Timer(const Duration(milliseconds: 2800), () {
        if (mounted) setState(() => gestureHintVisible = false);
      });
    }
    unawaited(_saveWithFeedback());
  }

  Widget _gestureEntry(BuildContext context) {
    final selectedIsEmpty = selected != null &&
        initial[selected! ~/ config.size][selected! % config.size] == 0 &&
        board[selected! ~/ config.size][selected! % config.size] == 0;
    return SizedBox(
      width: double.infinity,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: _GestureEntryPad(
          key: ValueKey(selectedIsEmpty),
          active: selectedIsEmpty,
          animated: gestureHintVisible,
          onDigit: _enter,
        ),
      ),
    );
  }

  void _feedback() {
    final settings = ref.read(gameSettingsProvider);
    if (settings.hapticFeedback) {
      unawaited(HapticFeedback.selectionClick());
    }
    if (settings.soundEffects) {
      unawaited(SystemSound.play(SystemSoundType.click));
    }
  }

  Widget _cell(int r, int c) {
    final value = board[r][c];
    final isFixed = initial[r][c] != 0;
    final isSelected = selected == r * config.size + c;
    final peer = _isPeer(r, c);
    final matchesSelectedNumber = selected != null &&
        value != 0 &&
        value == board[selected! ~/ config.size][selected! % config.size];
    final conflict = _hasConflict(r, c);
    final showMistakes = ref.watch(gameSettingsProvider).highlightMistakes;
    final semantic = context.sudokuColors;
    final colors = Theme.of(context).colorScheme;
    final rightBoxEdge = config.hasBoxes &&
        c < config.size - 1 &&
        c % config.boxColumns == config.boxColumns - 1;
    final bottomBoxEdge = config.hasBoxes &&
        r < config.size - 1 &&
        r % config.boxRows == config.boxRows - 1;
    final background = isSelected
        ? semantic.selectedCell
        : showMistakes && conflict
            ? semantic.conflictCell
            : matchesSelectedNumber
                ? semantic.matchingNumberCell
                : peer
                    ? semantic.peerCell
                    : colors.surface;
    final valueColor = showMistakes && conflict
        ? semantic.conflictText
        : isFixed
            ? semantic.fixedClue
            : semantic.playerEntry;
    final valueSize = switch (config.size) {
      3 => 30.0,
      6 => 24.0,
      _ => 19.0,
    };
    final gridLine = colors.outlineVariant;
    final normalSide = BorderSide(
      color: gridLine,
      width: SudokuBorders.hairline,
    );
    final boxSide = BorderSide(
      color: colors.outline,
      width: SudokuBorders.emphasis,
    );
    final selectionSide = BorderSide(
      color: semantic.selectedCellBorder,
      width: SudokuBorders.emphasis,
    );
    final border = Border(
      top: isSelected ? selectionSide : BorderSide.none,
      left: isSelected ? selectionSide : BorderSide.none,
      right: isSelected
          ? selectionSide
          : rightBoxEdge
              ? boxSide
              : normalSide,
      bottom: isSelected
          ? selectionSide
          : bottomBoxEdge
              ? boxSide
              : normalSide,
    );
    final description = value == 0
        ? 'Row ${r + 1}, column ${c + 1}, empty'
        : 'Row ${r + 1}, column ${c + 1}, $value${isFixed ? ', fixed clue' : ', player entry'}${showMistakes && conflict ? ', conflicting value' : ''}';
    return Semantics(
      label: description,
      selected: isSelected,
      button: true,
      onTap: _canEdit ? () => _selectCell(r, c) : null,
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('cell-$r-$c'),
          onTap: () => _selectCell(r, c),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            decoration: BoxDecoration(color: background, border: border),
            alignment: Alignment.center,
            child: value == 0
                ? _cellMarks(r, c)
                : Text(
                    '$value',
                    style: TextStyle(
                      color: valueColor,
                      fontSize: valueSize,
                      height: 1,
                      fontWeight: isFixed ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget? _cellMarks(int row, int column) {
    final settings = ref.watch(gameSettingsProvider);
    final manual = notes[row][column];
    final calculated = settings.showCandidates
        ? SudokuSolver(config).candidates(board, row, column).toSet()
        : <int>{};
    final displayed = {...calculated, ...manual};
    if (displayed.isEmpty) return null;
    final semantic = context.sudokuColors;
    final fontSize = switch (config.size) {
      3 => 15.0,
      6 => 10.0,
      _ => 8.5,
    };
    return GridView.count(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      children: config.digits.map((value) {
        final isManual = manual.contains(value);
        if (!displayed.contains(value)) return const SizedBox.shrink();
        return Tooltip(
          message:
              isManual ? 'Manual note $value' : 'Calculated candidate $value',
          child: Center(
            child: Text(
              '$value',
              key: ValueKey(isManual
                  ? 'manual-note-$row-$column-$value'
                  : 'calculated-candidate-$row-$column-$value'),
              style: TextStyle(
                fontSize: fontSize,
                height: 1,
                fontWeight: isManual ? FontWeight.w700 : FontWeight.w400,
                color: isManual
                    ? semantic.manualNote
                    : semantic.calculatedCandidate,
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  bool _isPeer(int row, int column) {
    if (selected == null) return false;
    final selectedRow = selected! ~/ config.size;
    final selectedColumn = selected! % config.size;
    if (row == selectedRow || column == selectedColumn) return true;
    return config.hasBoxes &&
        row ~/ config.boxRows == selectedRow ~/ config.boxRows &&
        column ~/ config.boxColumns == selectedColumn ~/ config.boxColumns;
  }

  bool _hasConflict(int row, int column) {
    final value = board[row][column];
    if (value == 0) return false;
    for (var i = 0; i < config.size; i++) {
      if (i != column && board[row][i] == value) return true;
      if (i != row && board[i][column] == value) return true;
    }
    if (config.hasBoxes) {
      final rowStart = row ~/ config.boxRows * config.boxRows;
      final columnStart = column ~/ config.boxColumns * config.boxColumns;
      for (var r = rowStart; r < rowStart + config.boxRows; r++) {
        for (var c = columnStart; c < columnStart + config.boxColumns; c++) {
          if ((r != row || c != column) && board[r][c] == value) return true;
        }
      }
    }
    return false;
  }

  Widget _keypad(BuildContext context) {
    final digits = config.digits;
    final selectedValue = selected == null
        ? 0
        : board[selected! ~/ config.size][selected! % config.size];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the number pad a balanced matrix. A 5+4 wrap makes 1–9 look
        // accidental on phones and leaves a large empty pocket below them.
        const columns = 3;
        final width = constraints.maxWidth > 420 ? 420.0 : constraints.maxWidth;
        final colors = Theme.of(context).colorScheme;
        return Center(
          child: SizedBox(
            width: width,
            child: GridView.count(
              padding: EdgeInsets.zero,
              crossAxisCount: columns,
              mainAxisExtent: 56,
              mainAxisSpacing: SudokuSpacing.sm,
              crossAxisSpacing: SudokuSpacing.sm,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: digits.map((digit) {
                final count = board.fold<int>(
                    0,
                    (sum, row) =>
                        sum + row.where((value) => value == digit).length);
                final selectedDigit = selectedValue == digit;
                final completeDigit = count == config.size;
                final style = selectedDigit
                    ? FilledButton.styleFrom(
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                      )
                    : completeDigit
                        ? FilledButton.styleFrom(
                            backgroundColor: colors.surfaceContainerHigh,
                            foregroundColor: colors.onSurfaceVariant,
                          )
                        : null;
                return FilledButton.tonal(
                  key: ValueKey('digit-$digit'),
                  onPressed:
                      _canEdit && !completeDigit ? () => _enter(digit) : null,
                  style: style,
                  child: Text(
                    '$digit',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                );
              }).toList(growable: false),
            ),
          ),
        );
      },
    );
  }
}

class _GestureEntryPad extends StatefulWidget {
  const _GestureEntryPad({
    super.key,
    required this.active,
    required this.animated,
    required this.onDigit,
  });

  final bool active;
  final bool animated;
  final ValueChanged<int> onDigit;

  @override
  State<_GestureEntryPad> createState() => _GestureEntryPadState();
}

class _GestureEntryPadState extends State<_GestureEntryPad>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Offset? _start;
  Offset? _latest;

  @override
  void initState() {
    super.initState();
    if (widget.animated) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _GestureEntryPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animated && !oldWidget.animated) {
      _pulse.repeat(reverse: true);
    } else if (!widget.animated && oldWidget.animated) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _startDrag(DragStartDetails details) {
    if (!widget.active) return;
    _start = details.localPosition;
    _latest = details.localPosition;
  }

  void _updateDrag(DragUpdateDetails details) {
    if (_start != null) _latest = details.localPosition;
  }

  void _finishDrag(DragEndDetails details) {
    final start = _start;
    final latest = _latest;
    _start = null;
    _latest = null;
    if (start == null || latest == null || !widget.active) return;
    final delta = latest - start;
    final distance = delta.distance;
    if (distance < 22) {
      widget.onDigit(5);
      return;
    }
    final horizontal =
        delta.dx.abs() < distance * .3 ? 0 : delta.dx.sign.toInt();
    final vertical = delta.dy.abs() < distance * .3 ? 0 : delta.dy.sign.toInt();
    final digit = (vertical + 1) * 3 + (horizontal + 1) + 1;
    widget.onDigit(digit);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    return Semantics(
      label: widget.active
          ? 'Swipe from 5 in eight directions to choose a number'
          : 'Select an empty cell to use swipe entry',
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: SudokuSpacing.md,
          vertical: SudokuSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SudokuSpacing.sm,
                  vertical: SudokuSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.swipe_rounded, color: accent),
                        const SizedBox(width: SudokuSpacing.sm),
                        Text(
                          widget.active ? 'Swipe input' : 'Swipe entry ready',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: SudokuSpacing.xs),
                    Text(
                      widget.active
                          ? 'Start on 5 and drag in any direction to choose a digit.'
                          : 'Select an empty cell to activate the gesture pad.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: SudokuSpacing.sm),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _startDrag,
              onPanUpdate: _updateDrag,
              onPanEnd: _finishDrag,
              child: SizedBox(
                width: 148,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.active) ...[
                      _directionIcon(Icons.north_west_rounded,
                          const Alignment(-.72, -.68), accent),
                      _directionIcon(
                          Icons.north_rounded, const Alignment(0, -.9), accent),
                      _directionIcon(Icons.north_east_rounded,
                          const Alignment(.72, -.68), accent),
                      _directionIcon(
                          Icons.west_rounded, const Alignment(-.9, 0), accent),
                      _directionIcon(
                          Icons.east_rounded, const Alignment(.9, 0), accent),
                      _directionIcon(Icons.south_west_rounded,
                          const Alignment(-.72, .68), accent),
                      _directionIcon(
                          Icons.south_rounded, const Alignment(0, .9), accent),
                      _directionIcon(Icons.south_east_rounded,
                          const Alignment(.72, .68), accent),
                    ],
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, child) => Transform.scale(
                        scale: 1 + (_pulse.value * .08),
                        child: child,
                      ),
                      child: Container(
                        width: 58,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: widget.active
                              ? accent
                              : scheme.surfaceContainerHigh,
                          shape: BoxShape.circle,
                          boxShadow: widget.active
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: .28),
                                    blurRadius: 16,
                                    spreadRadius: 2,
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          '5',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: widget.active
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _directionIcon(IconData icon, Alignment alignment, Color color) =>
      Align(
        alignment: alignment,
        child: Icon(icon, size: 18, color: color.withValues(alpha: .72)),
      );
}

class _ResultDialog extends StatelessWidget {
  const _ResultDialog({
    required this.won,
    required this.configLabel,
    required this.difficultyLabel,
    required this.time,
    required this.hints,
    required this.mistakes,
    required this.message,
    required this.onPlayAgain,
    required this.onHome,
    required this.onStatistics,
    this.personalBest = false,
  });

  final bool won;
  final bool personalBest;
  final String configLabel;
  final String difficultyLabel;
  final String time;
  final int hints;
  final int mistakes;
  final String message;
  final VoidCallback onPlayAgain;
  final VoidCallback onHome;
  final VoidCallback onStatistics;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final semantic = context.sudokuColors;
    final accent = won ? colors.primary : colors.error;
    return Dialog(
      insetPadding: const EdgeInsets.all(SudokuSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(SudokuSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: .72, end: 1),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: won ? semantic.hintSurface : colors.errorContainer,
                  ),
                  child: Icon(
                    won ? Icons.emoji_events_rounded : Icons.flag_rounded,
                    size: 36,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: SudokuSpacing.md),
              Text(
                won ? 'You won!' : 'Game over',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: SudokuSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: SudokuSpacing.md),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: SudokuSpacing.xs,
                runSpacing: SudokuSpacing.xs,
                children: [
                  _ResultTag(label: configLabel),
                  _ResultTag(label: '$difficultyLabel difficulty'),
                  if (personalBest)
                    _ResultTag(
                      label: 'Personal best',
                      icon: Icons.stars_rounded,
                      color: colors.tertiaryContainer,
                      foreground: colors.onTertiaryContainer,
                    ),
                ],
              ),
              const SizedBox(height: SudokuSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: _ResultMetric(
                      icon: Icons.timer_outlined,
                      label: 'Time',
                      value: time,
                    ),
                  ),
                  const SizedBox(width: SudokuSpacing.sm),
                  Expanded(
                    child: _ResultMetric(
                      icon: Icons.lightbulb_outline_rounded,
                      label: 'Hints',
                      value: '$hints',
                    ),
                  ),
                  const SizedBox(width: SudokuSpacing.sm),
                  Expanded(
                    child: _ResultMetric(
                      icon: Icons.error_outline_rounded,
                      label: 'Mistakes',
                      value: '$mistakes',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SudokuSpacing.xl),
              AppFilledButton(
                onPressed: onPlayAgain,
                icon: Icons.replay_rounded,
                expand: true,
                child: const Text('Play again'),
              ),
              const SizedBox(height: SudokuSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: AppOutlinedButton(
                      onPressed: onHome,
                      icon: Icons.home_outlined,
                      expand: true,
                      child: const Text('Home'),
                    ),
                  ),
                  const SizedBox(width: SudokuSpacing.sm),
                  Expanded(
                    child: AppOutlinedButton(
                      onPressed: onStatistics,
                      icon: Icons.insights_outlined,
                      expand: true,
                      child: const Text('Statistics'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultTag extends StatelessWidget {
  const _ResultTag({
    required this.label,
    this.icon,
    this.color,
    this.foreground,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SudokuSpacing.md,
        vertical: SudokuSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(SudokuRadii.circular),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: foreground ?? scheme.onSurface),
            const SizedBox(width: SudokuSpacing.xs),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: foreground ?? scheme.onSurface,
                ),
          ),
        ],
      ),
    );
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: SudokuSpacing.xs,
          vertical: SudokuSpacing.md,
        ),
        child: Column(
          children: [
            Icon(icon,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: SudokuSpacing.xs),
            Text(value, style: Theme.of(context).textTheme.titleMedium),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      );
}
