import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../data/database/local_database.dart';
import '../../data/repositories/sudoku_repository.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late Future<Map<String, Object?>> data;
  late DateTime calendarMonth;

  @override
  void initState() {
    super.initState();
    calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);
    data = SudokuRepository(LocalDatabase.instance).progressSnapshot();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Statistics')),
        body: FutureBuilder<Map<String, Object?>>(
          future: data,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                  child: Text(
                      'Statistics could not be loaded: ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final result = snapshot.data!;
            final overall =
                Map<String, Object?>.from(result['overall']! as Map);
            final byMode = (result['by_mode']! as List)
                .cast<Map<String, Object?>>();
            final byDifficulty = (result['by_difficulty']! as List)
                .cast<Map<String, Object?>>();
            final dailyDates = (result['daily_dates']! as List).cast<String>();
            final recentWins = (result['recent_wins']! as List)
                .cast<Map<String, Object?>>();
            final winRate = overall['win_rate']! as double;

            return ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 10, runSpacing: 10, children: [
                _Metric('Played', '${overall['games_played']}'),
                _Metric('Won', '${overall['games_won']}'),
                _Metric('Lost', '${overall['games_lost']}'),
                _Metric('Abandoned', '${overall['games_abandoned']}'),
                _Metric('Win rate', '${(winRate * 100).toStringAsFixed(1)}%'),
                _Metric('Average completion',
                    _duration(overall['average_seconds'] as int?)),
                _Metric('Best time',
                    _duration(overall['best_seconds'] as int?)),
                _Metric('Current daily streak',
                    '${overall['current_streak']}'),
                _Metric('Longest daily streak',
                    '${overall['longest_streak']}'),
                _Metric('Hints', '${overall['hints_used']}'),
                _Metric('Mistakes', '${overall['mistakes_made']}'),
              ]),
              const SizedBox(height: 20),
              Text('By board size',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _OutcomeBreakdown(
                  rows: byMode, labels: const ['Mini', 'Compact', 'Classic']),
              const SizedBox(height: 16),
              Text('By difficulty',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _OutcomeBreakdown(
                  rows: byDifficulty,
                  labels: const ['Easy', 'Medium', 'Hard', 'Expert']),
              const SizedBox(height: 16),
              Text('Wins by difficulty',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: _CategoryChart(
                  rows: _chartRows(byDifficulty),
                  labels: const ['Easy', 'Medium', 'Hard', 'Expert'],
                ),
              ),
              const SizedBox(height: 16),
              Text('Wins by board size',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: _CategoryChart(
                  rows: _chartRows(byMode),
                  labels: const ['Mini', 'Compact', 'Classic'],
                ),
              ),
              const SizedBox(height: 20),
              Text('Daily challenge calendar',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _DailyCalendar(
                month: calendarMonth,
                completedDates: dailyDates.toSet(),
                onPrevious: () => setState(() => calendarMonth =
                    DateTime(calendarMonth.year, calendarMonth.month - 1)),
                onNext: () => setState(() => calendarMonth =
                    DateTime(calendarMonth.year, calendarMonth.month + 1)),
              ),
              const SizedBox(height: 20),
              Text('Recent wins',
                  style: Theme.of(context).textTheme.titleMedium),
              if (recentWins.isEmpty)
                const ListTile(title: Text('No completed games yet')),
              ...recentWins.take(10).map((row) => ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(
                        '${_mode(row['mode']! as int)} · ${_difficulty(row['difficulty']! as int)}'),
                    subtitle: Text(
                        DateTime.parse(row['completed_at']! as String)
                            .toLocal()
                            .toString()
                            .substring(0, 16)),
                    trailing: Text(_duration(row['seconds']! as int)),
                  )),
            ]);
          },
        ),
      );

  List<Map<String, Object?>> _chartRows(
          List<Map<String, Object?>> breakdown) =>
      breakdown
          .map((row) => {
                'category': row['category'],
                'games': row['won'],
              })
          .toList();

  static String _duration(int? seconds) => seconds == null
      ? '—'
      : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  static String _mode(int mode) => ['Mini', 'Compact', 'Classic'][mode];
  static String _difficulty(int difficulty) =>
      ['Easy', 'Medium', 'Hard', 'Expert'][difficulty];
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: 5),
                      Text(value, style: Theme.of(context).textTheme.titleLarge)
                    ]))),
      );
}

class _OutcomeBreakdown extends StatelessWidget {
  const _OutcomeBreakdown({required this.rows, required this.labels});
  final List<Map<String, Object?>> rows;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(
          children: [
            for (var index = 0; index < labels.length; index++)
              ListTile(
                title: Text(labels[index]),
                subtitle: Text(
                    'Played ${rows[index]['played']} · Won ${rows[index]['won']} · Lost ${rows[index]['lost']} · Abandoned ${rows[index]['abandoned']}'),
                dense: true,
              ),
          ],
        ),
      );
}

class _CategoryChart extends StatelessWidget {
  const _CategoryChart({required this.rows, required this.labels});
  final List<Map<String, Object?>> rows;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final counts = List<double>.filled(labels.length, 0);
    for (final row in rows) {
      final category = row['category']! as int;
      final count = row['games']! as int;
      counts[category] = count.toDouble();
    }
    final maxCount = counts.reduce((a, b) => a > b ? a : b);
    return BarChart(BarChartData(
      maxY: (maxCount + 1).ceilToDouble(),
      barGroups: [
        for (var i = 0; i < counts.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
                toY: counts[i],
                color: Theme.of(context).colorScheme.primary,
                width: 28,
                borderRadius: BorderRadius.circular(5))
          ])
      ],
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
            sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, _) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(labels[value.toInt()])))),
      ),
      borderData: FlBorderData(show: false),
      gridData: const FlGridData(show: false),
    ));
  }
}

class _DailyCalendar extends StatelessWidget {
  const _DailyCalendar({
    required this.month,
    required this.completedDates,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final Set<String> completedDates;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final firstOffset = DateTime(month.year, month.month, 1).weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final now = DateTime.now();
    final isCurrentMonth = month.year == now.year && month.month == now.month;
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                    tooltip: 'Previous month',
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Text(
                    '${_monthName(month.month)} ${month.year}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: isCurrentMonth ? null : onNext,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final weekday in weekdays)
                  Expanded(
                    child: Center(
                      child: Text(weekday,
                          style: Theme.of(context).textTheme.labelMedium),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: List.generate(42, (index) {
                final day = index - firstOffset + 1;
                if (day < 1 || day > daysInMonth) {
                  return const SizedBox.shrink();
                }
                final date = DateTime(month.year, month.month, day);
                final key = _dateKey(date);
                final completed = completedDates.contains(key);
                final isToday =
                    date.year == now.year &&
                    date.month == now.month &&
                    date.day == now.day;
                final colors = Theme.of(context).colorScheme;
                return Semantics(
                  label: completed
                      ? '$key, daily challenge completed'
                      : '$key, no completed challenge',
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: completed ? colors.primaryContainer : null,
                      border: isToday
                          ? Border.all(color: colors.primary, width: 1.5)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$day',
                      style: TextStyle(
                        color: completed ? colors.onPrimaryContainer : null,
                        fontWeight:
                            completed ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(context).colorScheme.primaryContainer,
                  ),
                ),
                const SizedBox(width: 8),
                const Text('Daily challenge completed'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _monthName(int month) => const [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ][month - 1];

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
