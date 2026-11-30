import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../data/database/local_database.dart';
import '../../../../data/repositories/sudoku_repository.dart';
import '../../../sudoku/domain/engine/sudoku_generator.dart';
import '../../../sudoku/domain/engine/difficulty_evaluator.dart';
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
  Future<int>? pendingGameInsert;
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
        state == AppLifecycleState.inactive) {
      if (gameOutcome == null && !resultRecording) {
        unawaited(_saveWithFeedback());
      }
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
      finished = saved['finished']! as bool;
      gameOver = saved['gameOver'] as bool? ?? false;
      gameOutcome = saved['outcome'] as String?;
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
    if (!finished && ref.read(gameSettingsProvider).timerEnabled) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && !paused && lifecycleActive && !finished) {
          setState(() => elapsed++);
        }
      });
    }
  }

  _GameSnapshot _snapshot() =>
      _GameSnapshot.capture(board, notes, mistakes, hints);

  void _recordUndo(_GameSnapshot snapshot) {
    undoStack.add(snapshot);
    redoStack.clear();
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
        'elapsed': elapsed,
        'mistakes': mistakes,
        'hints': hints,
        'finished': finished,
        'gameOver': gameOver,
        'outcome': gameOutcome,
        'dailyDate': dailyDate,
        'seed': puzzleSeed,
      };
  SudokuRepository get _repository =>
      widget.repository ?? SudokuRepository(LocalDatabase.instance);

  Future<void> _save() async {
    if (gameOutcome != null) return;
    final payload = _serialize();
    final pending = pendingGameInsert;
    if (pending != null) {
      gameId = await pending;
      if (gameOutcome == null) {
        await _repository.save(payload, id: gameId);
      }
      return;
    }
    final existingId = gameId;
    if (existingId != null) {
      await _repository.save(payload, id: existingId);
      return;
    }
    final insert = _repository.save(payload);
    pendingGameInsert = insert;
    try {
      gameId = await insert;
    } finally {
      pendingGameInsert = null;
    }
  }

  Future<void> _saveWithFeedback() async {
    try {
      await _save();
    } catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    }
  }

  void _reportPersistenceError(Object error, StackTrace stackTrace) {
    if (mounted) {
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
    timer?.cancel();
    if (gameOutcome == null && !resultRecording) {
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
        if (value != solution[r][c]) mistakes++;
        final limit = ref.read(gameSettingsProvider).mistakeLimit;
        if (limit != null && mistakes >= limit) {
          gameOver = true;
          finished = true;
          timer?.cancel();
        } else if (_isComplete()) {
          finished = true;
          timer?.cancel();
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

  bool get _canEdit => !paused && !finished && !gameOver;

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
      if (gameId == null || pendingGameInsert != null) await _save();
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
      if (gameId == null || pendingGameInsert != null) await _save();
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
  }

  void _redo() {
    if (!_canEdit || redoStack.isEmpty) return;
    setState(() {
      undoStack.add(_snapshot());
      _restoreSnapshot(redoStack.removeLast());
    });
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
    for (final step in evaluation.techniques) {
      final placement = step.placement;
      if (placement != null &&
          placement.$1 == row &&
          placement.$2 == column &&
          SudokuSolver(config).isAllowed(board, row, column, placement.$3)) {
        _applyHint(
          row,
          column,
          placement.$3,
          'Logical hint for R${row + 1}C${column + 1}: ${step.technique.label}.',
        );
        return;
      }
    }
    _showMessage(
        'No direct logical placement is currently available for R${row + 1}C${column + 1}. Use Next logical hint to see another cell.');
  }

  void _hintNext() {
    if (!_canEdit) {
      _showMessage('Hints are unavailable while the game is paused or over.');
      return;
    }
    final evaluation = DifficultyEvaluator(config).evaluate(board);
    for (final step in evaluation.techniques) {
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
          'Logical hint for R${row + 1}C${column + 1}: ${step.technique.label}.',
        );
        return;
      }
    }
    for (var row = 0; row < config.size; row++) {
      for (var column = 0; column < config.size; column++) {
        if (board[row][column] == 0 &&
            initial[row][column] == 0 &&
            SudokuSolver(config)
                .isAllowed(board, row, column, solution[row][column])) {
          _applyHint(
            row,
            column,
            solution[row][column],
            'Solution reveal (not a logical deduction) for R${row + 1}C${column + 1}.',
          );
          return;
        }
      }
    }
    _showMessage(
        'No rule-valid logical or solution hint is available until current conflicts are resolved.');
  }

  void _applyHint(int row, int column, int value, String explanation) {
    if (!_canEdit || board[row][column] != 0 || initial[row][column] != 0) {
      return;
    }
    if (!SudokuSolver(config).isAllowed(board, row, column, value)) {
      _showMessage('That hint would conflict with the current board.');
      return;
    }
    final before = _snapshot();
    setState(() {
      hints++;
      board[row][column] = value;
      notes[row][column].clear();
      if (_isComplete()) {
        finished = true;
        timer?.cancel();
      }
      if (_snapshotDiffers(before)) _recordUndo(before);
    });
    _showMessage(explanation);
    if (finished) unawaited(_completeGame());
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
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(config.label), actions: [
        IconButton(
            key: const ValueKey('pause-resume'),
            tooltip: paused ? 'Resume' : 'Pause',
            onPressed: finished ? null : () => setState(() => paused = !paused),
            icon: Icon(paused ? Icons.play_arrow : Icons.pause)),
        IconButton(
            tooltip: 'Save game',
            onPressed: _saveWithFeedback,
            icon: const Icon(Icons.save_outlined))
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
                                    ? (v) => setState(() => noteMode = v)
                                    : null),
                            IconButton(
                                key: const ValueKey('hint-selected'),
                                tooltip: 'Hint selected cell',
                                onPressed: _hintSelected,
                                icon: const Icon(Icons.lightbulb_outline)),
                            IconButton(
                                key: const ValueKey('hint-next'),
                                tooltip: 'Next logical hint',
                                onPressed: _hintNext,
                                icon:
                                    const Icon(Icons.tips_and_updates_outlined))
                          ])),
                  const Spacer(),
                  _keypad(context),
                  const SizedBox(height: 12)
                ])));
      })));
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
    final wrong = value != 0 && !isFixed && value != solution[r][c];
    final showMistakes = ref.watch(gameSettingsProvider).highlightMistakes;
    final thick = config.hasBoxes &&
        ((r % config.boxRows == config.boxRows - 1 && r < config.size - 1) ||
            (c % config.boxColumns == config.boxColumns - 1 &&
                c < config.size - 1));
    return InkWell(
        key: ValueKey('cell-$r-$c'),
        onTap: () => setState(() => selected = r * config.size + c),
        child: Container(
            decoration: BoxDecoration(
                color: sel
                    ? Theme.of(context).colorScheme.primaryContainer
                    : showMistakes && (wrong || conflict)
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
                        color:
                            wrong ? Theme.of(context).colorScheme.error : null,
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
