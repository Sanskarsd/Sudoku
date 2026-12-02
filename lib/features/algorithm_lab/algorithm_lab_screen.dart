import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import '../sudoku/domain/models/sudoku_config.dart';
import 'solver_trace.dart';

enum _PlaybackSpeed {
  slow('Slow', Duration(milliseconds: 350)),
  relaxed('Relaxed', Duration(milliseconds: 160)),
  normal('Normal', Duration(milliseconds: 60)),
  fast('Fast', Duration(milliseconds: 15));

  const _PlaybackSpeed(this.label, this.interval);

  final String label;
  final Duration interval;
}

class AlgorithmLabScreen extends StatefulWidget {
  const AlgorithmLabScreen({super.key});

  @override
  State<AlgorithmLabScreen> createState() => _AlgorithmLabScreenState();
}

class _AlgorithmLabScreenState extends State<AlgorithmLabScreen> {
  static const _puzzle = [
    [0, 0, 3, 0, 2, 0, 6, 0, 0],
    [9, 0, 0, 3, 0, 5, 0, 0, 1],
    [0, 0, 1, 8, 0, 6, 4, 0, 0],
    [0, 0, 8, 1, 0, 2, 9, 0, 0],
    [7, 0, 0, 0, 0, 0, 0, 0, 8],
    [0, 0, 6, 7, 0, 8, 2, 0, 0],
    [0, 0, 2, 6, 0, 9, 5, 0, 0],
    [8, 0, 0, 2, 0, 3, 0, 0, 9],
    [0, 0, 5, 0, 1, 0, 3, 0, 0],
  ];

  SolverAlgorithm algorithm = SolverAlgorithm.mrvBacktracking;
  SolverRun? run;
  List<(SolverAlgorithm, SolverMetrics, int)>? comparison;
  int eventIndex = 0;
  Timer? timer;
  _PlaybackSpeed playbackSpeed = _PlaybackSpeed.relaxed;

  List<List<int>> get replayBoard {
    final board = _puzzle.map(List<int>.of).toList();
    for (final event in run?.events.take(eventIndex) ?? const <SolverEvent>[]) {
      if (event.row < 0) continue;
      if (event.type == SolverEventType.assignment) {
        board[event.row][event.column] = event.value;
      } else if (event.type == SolverEventType.backtrack) {
        board[event.row][event.column] = 0;
      }
    }
    return board;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _start() {
    timer?.cancel();
    final next =
        const TracedSudokuSolver(SudokuConfig.classic).run(_puzzle, algorithm);
    setState(() {
      run = next;
      eventIndex = 0;
    });
  }

  void _togglePlayback() {
    if (run == null) _start();
    if (timer?.isActive ?? false) {
      timer?.cancel();
      setState(() {});
      return;
    }
    _startTimer();
  }

  void _startTimer() {
    timer?.cancel();
    timer = Timer.periodic(playbackSpeed.interval, (_) {
      if (!mounted || run == null || eventIndex >= run!.events.length) {
        timer?.cancel();
        if (mounted) setState(() {});
        return;
      }
      setState(() => eventIndex++);
    });
    setState(() {});
  }

  void _step() {
    if (run == null) _start();
    if (run != null && eventIndex < run!.events.length) {
      setState(() => eventIndex++);
    }
  }

  void _compare() {
    final solver = const TracedSudokuSolver(SudokuConfig.classic);
    SolverMetrics median(List<SolverMetrics> runs) {
      int middle(int Function(SolverMetrics) read) {
        final values = runs.map(read).toList()..sort();
        return values[values.length ~/ 2];
      }

      return SolverMetrics(
        recursiveCalls: middle((run) => run.recursiveCalls),
        candidateChecks: middle((run) => run.candidateChecks),
        assignments: middle((run) => run.assignments),
        backtracks: middle((run) => run.backtracks),
        maxDepth: middle((run) => run.maxDepth),
        duration: Duration(
            microseconds: middle((run) => run.duration.inMicroseconds)),
        solved: runs.every((run) => run.solved),
      );
    }

    setState(() {
      comparison = SolverAlgorithm.values.map((value) {
        solver.run(_puzzle, value); // warm-up, excluded from the sample
        final runs = List.generate(5, (_) => solver.run(_puzzle, value));
        final metrics = median(runs.map((run) => run.metrics).toList());
        final steps = runs.map((run) => run.events.length).toList()..sort();
        return (value, metrics, steps[steps.length ~/ 2]);
      }).toList(growable: false);
    });
  }

  String _algorithmName(SolverAlgorithm value) => switch (value) {
        SolverAlgorithm.basicBacktracking => 'Basic backtracking',
        SolverAlgorithm.mrvBacktracking => 'MRV backtracking',
        SolverAlgorithm.bitmaskBacktracking => 'Bitmask backtracking',
        SolverAlgorithm.dlx => 'DLX / Algorithm X',
      };

  @override
  Widget build(BuildContext context) {
    final current =
        run == null || eventIndex == 0 ? null : run!.events[eventIndex - 1];
    final metrics = run?.metrics;
    return Scaffold(
      appBar: AppBar(title: const Text('Algorithm Lab')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SudokuSpacing.lg),
          children: [
            Text('Watch the search',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: SudokuSpacing.xs),
            Text('Compare two real solving strategies on the same puzzle.',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: SudokuSpacing.lg),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<SolverAlgorithm>(
                    initialValue: algorithm,
                    decoration: const InputDecoration(labelText: 'Algorithm'),
                    items: SolverAlgorithm.values
                        .map((value) => DropdownMenuItem(
                              value: value,
                              child: Text(_algorithmName(value)),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        timer?.cancel();
                        setState(() {
                          algorithm = value;
                          run = null;
                          eventIndex = 0;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  DropdownButtonFormField<_PlaybackSpeed>(
                    initialValue: playbackSpeed,
                    decoration:
                        const InputDecoration(labelText: 'Playback speed'),
                    items: _PlaybackSpeed.values
                        .map((value) => DropdownMenuItem(
                              value: value,
                              child: Text(value.label),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      playbackSpeed = value;
                      if (timer?.isActive ?? false) {
                        _startTimer();
                      } else {
                        setState(() {});
                      }
                    },
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _togglePlayback,
                          icon: Icon(timer?.isActive == true
                              ? Icons.pause
                              : Icons.play_arrow),
                          label:
                              Text(timer?.isActive == true ? 'Pause' : 'Start'),
                        ),
                      ),
                      const SizedBox(height: SudokuSpacing.sm),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: SudokuSpacing.sm,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _step,
                            icon: const Icon(Icons.skip_next),
                            label: const Text('Step'),
                          ),
                          IconButton(
                            tooltip: 'Reset',
                            onPressed: () => setState(() {
                              timer?.cancel();
                              run = null;
                              eventIndex = 0;
                            }),
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: SudokuSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: _compare,
                    icon: const Icon(Icons.compare_arrows_rounded),
                    label: const Text('Compare algorithms on this puzzle'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: SudokuSpacing.md),
            _board(context, replayBoard, current),
            const SizedBox(height: SudokuSpacing.md),
            _metrics(context, metrics, run?.events.length),
            if (run != null) ...[
              const SizedBox(height: SudokuSpacing.md),
              _steps(context, run!.events),
            ],
            if (comparison != null) ...[
              const SizedBox(height: SudokuSpacing.md),
              _comparison(context, comparison!),
            ],
            if (current != null) ...[
              const SizedBox(height: SudokuSpacing.md),
              Text('Latest event',
                  style: Theme.of(context).textTheme.titleMedium),
              Text(_eventDescription(current)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _board(
          BuildContext context, List<List<int>> board, SolverEvent? current) =>
      AppCard(
        padding: const EdgeInsets.all(SudokuSpacing.sm),
        child: AspectRatio(
          aspectRatio: 1,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 9),
            itemCount: 81,
            itemBuilder: (context, index) {
              final row = index ~/ 9, column = index % 9;
              final active = current?.row == row && current?.column == column;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: active
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant),
                ),
                child: Center(
                  child: Text('${board[row][column]}',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
              );
            },
          ),
        ),
      );

  Widget _metrics(
      BuildContext context, SolverMetrics? metrics, int? stepCount) {
    final values = metrics == null
        ? const [('Status', 'Ready')]
        : [
            ('Status', metrics.solved ? 'Solved' : 'No solution'),
            ('Steps', '${stepCount ?? 0}'),
            ('Recursive calls', '${metrics.recursiveCalls}'),
            ('Candidate checks', '${metrics.candidateChecks}'),
            ('Backtracks', '${metrics.backtracks}'),
            ('Max depth', '${metrics.maxDepth}'),
          ];
    return AppCard(
      child: Wrap(
        spacing: SudokuSpacing.lg,
        runSpacing: SudokuSpacing.md,
        children: values
            .map((entry) => SizedBox(
                  width: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.$1,
                          style: Theme.of(context).textTheme.labelSmall),
                      Text(entry.$2,
                          style: Theme.of(context).textTheme.titleMedium),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  Widget _steps(BuildContext context, List<SolverEvent> events) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Every step', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: SudokuSpacing.xs),
          Text('Step through the complete trace at your chosen pace.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: SudokuSpacing.sm),
          SizedBox(
            height: 320,
            child: Scrollbar(
              child: ListView.builder(
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final event = events[index];
                  final active = index == eventIndex - 1;
                  return Container(
                    color: active
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    padding:
                        const EdgeInsets.symmetric(vertical: SudokuSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Text('${index + 1}',
                              style: Theme.of(context).textTheme.labelMedium),
                        ),
                        Expanded(
                          child: Text(_eventDescription(event)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _comparison(BuildContext context,
      List<(SolverAlgorithm, SolverMetrics, int)> results) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Compare Algorithms',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: SudokuSpacing.sm),
          Text(
              'Same fixed puzzle; median of 5 measured runs after one warm-up.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: SudokuSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Algorithm')),
                DataColumn(label: Text('Steps')),
                DataColumn(label: Text('Calls')),
                DataColumn(label: Text('Checks')),
                DataColumn(label: Text('Assignments')),
                DataColumn(label: Text('Backtracks')),
                DataColumn(label: Text('Depth')),
                DataColumn(label: Text('Time')),
              ],
              rows: results
                  .map((entry) => DataRow(cells: [
                        DataCell(Text(_algorithmName(entry.$1))),
                        DataCell(Text('${entry.$3}')),
                        DataCell(Text('${entry.$2.recursiveCalls}')),
                        DataCell(Text('${entry.$2.candidateChecks}')),
                        DataCell(Text('${entry.$2.assignments}')),
                        DataCell(Text('${entry.$2.backtracks}')),
                        DataCell(Text('${entry.$2.maxDepth}')),
                        DataCell(Text('${entry.$2.duration.inMicroseconds}μs')),
                      ]))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  String _eventDescription(SolverEvent event) => switch (event.type) {
        SolverEventType.candidate =>
          'Testing ${event.value} at R${event.row + 1}C${event.column + 1}',
        SolverEventType.assignment =>
          'Placed ${event.value} at R${event.row + 1}C${event.column + 1}',
        SolverEventType.rejection =>
          'Rejected ${event.value} at R${event.row + 1}C${event.column + 1}',
        SolverEventType.backtrack =>
          'Backtracked from R${event.row + 1}C${event.column + 1}',
        SolverEventType.solved => 'Solution found',
      };
}
