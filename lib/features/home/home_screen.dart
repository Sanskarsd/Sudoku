import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import '../../data/database/local_database.dart';
import '../../data/repositories/sudoku_repository.dart';
import '../sudoku/domain/models/sudoku_config.dart';
import '../sudoku/domain/models/sudoku_puzzle.dart';
import '../sudoku/presentation/screens/game_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static bool _generationInFlight = false;

  final SudokuRepository _repository = SudokuRepository(LocalDatabase.instance);
  late Future<_HomeData> _homeData;
  SudokuMode _mode = SudokuMode.classic;
  SudokuDifficulty _difficulty = SudokuDifficulty.easy;
  bool _generating = false;
  Object? _generationError;
  int _generationRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _homeData = _loadHomeData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refresh();
  }

  @override
  void dispose() {
    _generationRequest++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<_HomeData> _loadHomeData() async {
    final today = DateTime.now();
    final dateKey = _dateKey(today);
    final results = await Future.wait<Object?>([
      _repository.latest(),
      _repository.progressSnapshot(),
      _repository.dailyCompleted(dateKey),
      _repository.activeDailyGame(dateKey),
    ]);
    return _HomeData(
      activeGame: results[0] as Map<String, Object?>?,
      statistics: results[1] as Map<String, Object?>,
      dailyCompleted: results[2] as bool,
      dailyInProgress: results[3] != null,
      today: today,
    );
  }

  void _refresh() => setState(() => _homeData = _loadHomeData());

  Future<void> _continueGame() async {
    _cancelPuzzleGeneration();
    try {
      final game = await GameScreen.loadLatest();
      if (!mounted) return;
      if (game == null) {
        _refresh();
        _showMessage('There is no active game to continue.');
        return;
      }
      await context.push('/game', extra: game);
      if (mounted) _refresh();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not restore the saved game: $error');
    }
  }

  Future<void> _openRoute(String route) async {
    _cancelPuzzleGeneration();
    await context.push(route);
    if (mounted) _refresh();
  }

  Future<void> _startGame() async {
    if (_generating) return;
    if (_generationInFlight) {
      _showMessage('Puzzle preparation is finishing. Please try again shortly.');
      return;
    }
    final request = ++_generationRequest;
    final config = SudokuConfig.fromMode(_mode);
    final requestedDifficulty = _difficulty;
    _generationInFlight = true;
    setState(() {
      _generating = true;
      _generationError = null;
    });

    late SudokuPuzzle puzzle;
    Object? generationError;
    try {
      puzzle = await GameScreen.createPuzzle(config, requestedDifficulty);
    } catch (error) {
      generationError = error;
    } finally {
      _generationInFlight = false;
      if (mounted && request == _generationRequest) {
        setState(() {
          _generating = false;
          _generationError = generationError;
        });
      }
    }

    if (!mounted || request != _generationRequest || generationError != null) {
      return;
    }
    try {
      await context.push('/game', extra: puzzle);
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) _showMessage('Could not open the game: $error');
    }
  }

  void _cancelPuzzleGeneration() {
    if (!_generating) return;
    _generationRequest++;
    setState(() {
      _generating = false;
      _generationError = null;
    });
  }

  void _selectMode(SudokuMode mode) {
    setState(() {
      _mode = mode;
      if (mode == SudokuMode.mini) _difficulty = SudokuDifficulty.easy;
      _generationError = null;
    });
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Icon(Icons.grid_on_rounded,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: SudokuSpacing.sm),
              const Text('Sudoku Master'),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Statistics',
              onPressed: () => _openRoute('/statistics'),
              icon: const Icon(Icons.insights_outlined),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: () => _openRoute('/settings'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: FutureBuilder<_HomeData>(
            future: _homeData,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _LoadError(
                  error: snapshot.error!,
                  onRetry: _refresh,
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: SudokuSizes.maximumContentWidth,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(SudokuSpacing.lg),
                    children: [
                      _intro(context),
                      const SizedBox(height: SudokuSpacing.lg),
                      _continueCard(context, snapshot.data!.activeGame),
                      const SizedBox(height: SudokuSpacing.md),
                      _newGameCard(context),
                      const SizedBox(height: SudokuSpacing.md),
                      _dailyCard(context, snapshot.data!),
                      const SizedBox(height: SudokuSpacing.md),
                      _statisticsCard(context, snapshot.data!.statistics),
                      const SizedBox(height: SudokuSpacing.md),
                      AppOutlinedButton(
                        onPressed: () => _openRoute('/saved-games'),
                        icon: Icons.bookmarks_outlined,
                        child: const Text('Saved games'),
                        expand: true,
                      ),
                      const SizedBox(height: SudokuSpacing.xl),
                    ],
                  ),
                  ),
              );
            },
          ),
        ),
      );

  Widget _intro(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: SudokuSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('A little logic, every day.',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: SudokuSpacing.xs),
            Text(
              'Play offline. Your progress stays on this device.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );

  Widget _continueCard(BuildContext context, Map<String, Object?>? game) {
    if (game == null) {
      return AppCard(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Row(
          children: [
            Icon(Icons.hourglass_empty_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No game in progress',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text('Start a puzzle whenever you’re ready.',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final config = SudokuConfig.fromMode(
      SudokuMode.values[game['mode']! as int],
    );
    final difficulty = SudokuDifficulty.values[game['difficulty']! as int];
    return AppCard(
      color: Theme.of(context).colorScheme.primaryContainer,
      padding: EdgeInsets.zero,
      child: ListTile(
        key: const ValueKey('continue-game'),
        contentPadding: const EdgeInsets.all(SudokuSpacing.lg),
        leading: Icon(Icons.play_circle_fill_rounded,
            size: 34, color: Theme.of(context).colorScheme.primary),
        title: Text('Continue game',
            style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text('${config.label} · ${_title(difficulty.name)}'),
        trailing: const Icon(Icons.arrow_forward_rounded),
        onTap: _continueGame,
      ),
    );
  }

  Widget _newGameCard(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New game', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: SudokuSpacing.xs),
            Text('Choose a board and difficulty.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )),
            const SizedBox(height: SudokuSpacing.md),
            Wrap(
              spacing: SudokuSpacing.sm,
              runSpacing: SudokuSpacing.xs,
              children: const [
                SudokuMode.classic,
                SudokuMode.compact,
                SudokuMode.mini,
              ].map((mode) {
                final label = switch (mode) {
                  SudokuMode.mini => 'Mini',
                  SudokuMode.compact => 'Compact',
                  SudokuMode.classic => 'Classic',
                };
                return ChoiceChip(
                  label: Text(label),
                  selected: _mode == mode,
                  onSelected: _generating ? null : (_) => _selectMode(mode),
                );
              }).toList(growable: false),
            ),
            if (_mode == SudokuMode.mini) ...[
              const SizedBox(height: SudokuSpacing.sm),
              Text(
                'Mini is a simplified 3×3 game with row and column rules only. Easy is its only difficulty.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: SudokuSpacing.md),
            Wrap(
              spacing: SudokuSpacing.xs,
              runSpacing: SudokuSpacing.xs,
              children: SudokuDifficulty.values.map((difficulty) {
                final supported = _mode != SudokuMode.mini ||
                    difficulty == SudokuDifficulty.easy;
                return ChoiceChip(
                  label: Text(_title(difficulty.name)),
                  selected: _difficulty == difficulty,
                  onSelected: !supported || _generating
                      ? null
                      : (_) => setState(() {
                            _difficulty = difficulty;
                            _generationError = null;
                          }),
                );
              }).toList(growable: false),
            ),
            if (_generationError != null) ...[
              const SizedBox(height: SudokuSpacing.sm),
              Text(
                'Could not create this puzzle: $_generationError',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: SudokuSpacing.lg),
            AppFilledButton(
              key: const ValueKey('start-home-game'),
              onPressed: _generating ? null : _startGame,
              icon: _generating ? null : Icons.play_arrow_rounded,
              child: _generating
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: SudokuSpacing.sm),
                        Text('Preparing puzzle…'),
                      ],
                    )
                  : const Text('Start game'),
              expand: true,
            ),
          ],
        ),
      );

  Widget _dailyCard(BuildContext context, _HomeData data) {
    final status = data.dailyCompleted
        ? 'Completed today'
        : data.dailyInProgress
            ? 'In progress · Continue today’s challenge'
            : 'Today’s Classic · Easy puzzle';
    final streak = (data.statistics['overall']! as Map<String, Object?>)
        ['current_streak']! as int;
    return AppCard(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      padding: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.all(SudokuSpacing.lg),
        leading: Icon(
          data.dailyCompleted ? Icons.task_alt_rounded : Icons.today_rounded,
          color: Theme.of(context).colorScheme.tertiary,
        ),
        title: Text('Daily challenge',
            style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(
          '$status\n${_dateLabel(data.today)} · $streak day streak',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.arrow_forward_rounded),
        onTap: () => _openRoute('/daily'),
      ),
    );
  }

  Widget _statisticsCard(
      BuildContext context, Map<String, Object?> statistics) {
    final overall = statistics['overall']! as Map<String, Object?>;
    final played = overall['games_played']! as int;
    final wins = overall['games_won']! as int;
    final decisiveGames = wins + (overall['games_lost']! as int);
    final rate = (overall['win_rate']! as num).toDouble();
    final best = overall['best_seconds'] as int?;
    final bestLabel = best == null ? '—' : _duration(best);
    return AppCard(
      padding: const EdgeInsets.all(SudokuSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 230;
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      'Your progress',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (compact)
                    IconButton(
                      tooltip: 'Statistics details',
                      onPressed: () => _openRoute('/statistics'),
                      icon: const Icon(Icons.arrow_forward_rounded),
                    )
                  else
                    SizedBox(
                      width: 72,
                      child: TextButton(
                        onPressed: () => _openRoute('/statistics'),
                        child: const Text('Details'),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: SudokuSpacing.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 270 ? 3 : 2;
              final spacing = SudokuSpacing.md;
              final itemWidth = (constraints.maxWidth -
                      spacing * (columns - 1)) /
                  columns;
              return Wrap(
                spacing: spacing,
                runSpacing: SudokuSpacing.sm,
                children: [
                  SizedBox(
                    width: itemWidth,
                    child: _stat(context, 'Played', '$played'),
                  ),
                  SizedBox(
                    width: itemWidth,
                    child: _stat(
                      context,
                      'Win rate',
                      decisiveGames == 0 ? '—' : '${(rate * 100).round()}%',
                    ),
                  ),
                  SizedBox(
                    width: itemWidth,
                    child: _stat(context, 'Best', bestLabel),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: SudokuSpacing.xs),
          Text('$wins wins recorded',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )),
        ],
      ),
    );
  }

  Widget _stat(BuildContext context, String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      );

  static String _title(String value) =>
      '${value[0].toUpperCase()}${value.substring(1)}';

  static String _duration(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class _HomeData {
  const _HomeData({
    required this.activeGame,
    required this.statistics,
    required this.dailyCompleted,
    required this.dailyInProgress,
    required this.today,
  });

  final Map<String, Object?>? activeGame;
  final Map<String, Object?> statistics;
  final bool dailyCompleted;
  final bool dailyInProgress;
  final DateTime today;
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(SudokuSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined,
                  color: Theme.of(context).colorScheme.error, size: 36),
              const SizedBox(height: SudokuSpacing.md),
              Text('Home data could not be loaded.',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: SudokuSpacing.xs),
              Text('$error', textAlign: TextAlign.center),
              const SizedBox(height: SudokuSpacing.md),
              AppOutlinedButton(
                onPressed: onRetry,
                icon: Icons.refresh_rounded,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
}
