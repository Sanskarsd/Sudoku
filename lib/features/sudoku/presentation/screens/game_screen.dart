import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

enum _GameMenuAction { restart, abandon }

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
  bool noteMode = false,
      paused = false,
      finished = false,
      gameOver = false,
      lifecycleActive = true;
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
      gameOver = (saved['gameOver'] as bool? ?? false) ||
          gameOutcome == 'lost';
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
    _startTimer();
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
        .map((entry) => _GameSnapshot.fromJson(
            Map<String, Object?>.from(entry as Map)))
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
    if (gameOutcome == null &&
        !resultRecording &&
        !redirectingToSavedDaily) {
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

  Future<void> _restartPuzzle() async {
    if (resultRecording || controlDialogOpen) return;
    controlDialogOpen = true;
    try {
      final confirmed = await showDialog<bool>(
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
      );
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
        if (createNewIdentity) gameId = null;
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
      builder: (context) => AlertDialog(
        title: const Text('Game over'),
        content: Text('You reached the $mistakes mistake limit.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'))
        ],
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
    });
    unawaited(_saveWithFeedback());
  }

  void _redo() {
    if (!_canEdit || redoStack.isEmpty) return;
    setState(() {
      undoStack.add(_snapshot());
      _restoreSnapshot(redoStack.removeLast());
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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child:
                      Text(note, style: Theme.of(context).textTheme.bodySmall),
                ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: explanations.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final explanation = explanations[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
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
                                  style:
                                      Theme.of(context).textTheme.labelLarge),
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
                            for (var i = 0;
                                i < explanation.reasoning.length;
                                i++)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                    '${i + 1}. ${explanation.reasoning[i]}'),
                              ),
                            const SizedBox(height: 12),
                            Text('Deduction',
                                style: Theme.of(context).textTheme.labelLarge),
                            Text(explanation.deduction),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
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
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Puzzle complete!'),
                content: Text(
                    'Solved in ${_time()} with $mistakes mistakes and $hints hints.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'))
                ]));
  }

  String _time() =>
      '${(elapsed ~/ 60).toString().padLeft(2, '0')}:${(elapsed % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => PopScope<Object?>(
      canPop: !_activeGame,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeGame) unawaited(_requestExit());
      },
      child: Scaffold(
      appBar: AppBar(
          leading: BackButton(onPressed: () => unawaited(_requestExit())),
          title: Text(config.label), actions: [
        IconButton(
            key: const ValueKey('pause-resume'),
            tooltip: paused ? 'Resume' : 'Pause',
            onPressed: !_activeGame || resultRecording
                ? null
                : () {
                    setState(() => paused = !paused);
                    if (paused) {
                      _stopTimer();
                    } else {
                      _startTimer();
                    }
                    unawaited(_saveWithFeedback());
                  },
            icon: Icon(paused ? Icons.play_arrow : Icons.pause)),
        IconButton(
            tooltip: 'Save game',
            onPressed: _saveWithFeedback,
            icon: const Icon(Icons.save_outlined)),
        PopupMenuButton<_GameMenuAction>(
          tooltip: 'Game options',
          onSelected: (action) {
            if (action == _GameMenuAction.restart) {
              unawaited(_restartPuzzle());
            } else {
              unawaited(_confirmAbandon());
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: _GameMenuAction.restart,
              child: Text('Restart puzzle'),
            ),
            if (_activeGame)
              const PopupMenuItem(
                value: _GameMenuAction.abandon,
                child: Text('Abandon game'),
              ),
          ],
        ),
      ]),
      body: SafeArea(child: LayoutBuilder(builder: (context, constraints) {
        final boardWidth = constraints.maxWidth - 32;
        final boardHeight = constraints.maxHeight * .55;
        final side = boardWidth < boardHeight ? boardWidth : boardHeight;
        return Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(difficulty.name.toUpperCase(),
                                style: Theme.of(context).textTheme.labelLarge),
                            Text(
                                ref.watch(gameSettingsProvider).timerEnabled
                                    ? _time()
                                    : 'Timer off',
                                style: Theme.of(context).textTheme.titleMedium),
                            Text('Mistakes $mistakes'),
                            Text('Hints $hints'),
                          ])),
                  SizedBox(
                      width: side,
                      height: side,
                      child: paused
                          ? const Center(child: Text('Game paused'))
                          : _board()),
                  Padding(
                      padding: const EdgeInsets.all(8),
                      child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 4,
                          children: [
                            IconButton(
                                key: const ValueKey('undo'),
                                tooltip: 'Undo',
                                onPressed: !_canEdit || undoStack.isEmpty
                                    ? null
                                    : _undo,
                                icon: const Icon(Icons.undo)),
                            IconButton(
                                key: const ValueKey('redo'),
                                tooltip: 'Redo',
                                onPressed: !_canEdit || redoStack.isEmpty
                                    ? null
                                    : _redo,
                                icon: const Icon(Icons.redo)),
                            IconButton(
                                key: const ValueKey('clear-cell'),
                                tooltip: 'Clear cell',
                                onPressed: _canEdit ? _clear : null,
                                icon: const Icon(Icons.backspace_outlined)),
                            FilterChip(
                                key: const ValueKey('note-mode'),
                                label: const Text('Notes'),
                                selected: noteMode,
                                onSelected: _canEdit
                                    ? (v) {
                                        setState(() => noteMode = v);
                                        unawaited(_saveWithFeedback());
                                      }
                                    : null),
                            IconButton(
                                key: const ValueKey('hint-selected'),
                                tooltip: 'Hint selected cell',
                                onPressed: _hintSelected,
                                icon: const Icon(Icons.lightbulb_outline)),
                            IconButton(
                                key: const ValueKey('hint-next'),
                                tooltip: 'Next logical step',
                                onPressed: _hintNext,
                                icon: const Icon(
                                    Icons.tips_and_updates_outlined)),
                            IconButton(
                                key: const ValueKey('hint-reveal'),
                                tooltip: 'Solution reveal',
                                onPressed: _solutionReveal,
                                icon: const Icon(Icons.visibility_outlined))
                          ])),
                  const Spacer(),
                  _keypad(context),
                  const SizedBox(height: 12)
                ])));
      }))));
  Widget _board() => Column(
      children: List.generate(
          config.size,
          (r) => Expanded(
              child: Row(
                  children: List.generate(
                      config.size, (c) => Expanded(child: _cell(r, c)))))));
  Widget _cell(int r, int c) {
    final value = board[r][c],
        isFixed = initial[r][c] != 0,
        sel = selected == r * config.size + c,
        peer = _isPeer(r, c),
        match = selected != null &&
            value != 0 &&
            value == board[selected! ~/ config.size][selected! % config.size];
    final conflict = _hasConflict(r, c);
    final showMistakes = ref.watch(gameSettingsProvider).highlightMistakes;
    final thick = config.hasBoxes &&
        ((r % config.boxRows == config.boxRows - 1 && r < config.size - 1) ||
            (c % config.boxColumns == config.boxColumns - 1 &&
                c < config.size - 1));
    return InkWell(
        key: ValueKey('cell-$r-$c'),
        onTap: () {
          if (!_canEdit) return;
          setState(() => selected = r * config.size + c);
          unawaited(_saveWithFeedback());
        },
        child: Container(
            decoration: BoxDecoration(
                color: sel
                    ? Theme.of(context).colorScheme.primaryContainer
                    : showMistakes && conflict
                        ? Theme.of(context).colorScheme.errorContainer
                        : match
                            ? Theme.of(context).colorScheme.tertiaryContainer
                            : peer
                                ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                : null,
                border: Border(
                    right: BorderSide(
                        color: Theme.of(context).dividerColor,
                        width: thick ? 2 : 0.5),
                    bottom: BorderSide(
                        color: Theme.of(context).dividerColor,
                        width: thick ? 2 : 0.5))),
            alignment: Alignment.center,
            child: value == 0
                ? _cellMarks(r, c)
                : Text('$value',
                    style: TextStyle(
                        fontWeight:
                            isFixed ? FontWeight.bold : FontWeight.normal,
                        color: null,
                        fontSize: 22))));
  }

  Widget? _cellMarks(int row, int column) {
    final settings = ref.watch(gameSettingsProvider);
    final manual = notes[row][column];
    final calculated = settings.showCandidates
        ? SudokuSolver(config).candidates(board, row, column).toSet()
        : <int>{};
    final displayed = {...calculated, ...manual}.toList()..sort();
    if (displayed.isEmpty) return null;

    if (!settings.showCandidates) {
      return Wrap(
        alignment: WrapAlignment.center,
        children: displayed
            .map((value) => Text(
                  '$value ',
                  key: ValueKey('manual-note-$row-$column-$value'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ))
            .toList(),
      );
    }

    // Three columns fit Mini and Compact notes as well as Classic's 3×3 grid.
    return GridView.count(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      children: displayed.map((value) {
        final isManual = manual.contains(value);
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
                fontSize: config.size == 9 ? 8 : 10,
                fontWeight: isManual ? FontWeight.bold : FontWeight.normal,
                color: isManual
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }).toList(),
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
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: digits
                .map((n) => SizedBox(
                    width: config.size == 9 ? 38 : 52,
                    height: 48,
                    child: FilledButton.tonal(
                        key: ValueKey('digit-$n'),
                        onPressed: () => _enter(n),
                        child:
                            Text('$n', style: const TextStyle(fontSize: 19)))))
                .toList()));
  }
}
