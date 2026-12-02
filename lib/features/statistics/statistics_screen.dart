import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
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
  final SudokuRepository _repository = SudokuRepository(LocalDatabase.instance);

  @override
  void initState() {
    super.initState();
    calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);
    data = _repository.progressSnapshot();
  }

  void _reload() => setState(() => data = _repository.progressSnapshot());

  Future<void> _export() async {
    try {
      final snapshot = await _repository.progressSnapshot();
      final overall = snapshot['overall']! as Map<String, Object?>;
      final byMode =
          (snapshot['by_mode']! as List).cast<Map<String, Object?>>();
      final byDifficulty =
          (snapshot['by_difficulty']! as List).cast<Map<String, Object?>>();
      final lines = <String>['section,metric,value'];
      for (final entry in overall.entries) {
        lines.add('overall,${entry.key},${entry.value ?? ''}');
      }
      for (var index = 0; index < byMode.length; index++) {
        for (final entry in byMode[index].entries) {
          lines.add('mode_$index,${entry.key},${entry.value}');
        }
      }
      for (var index = 0; index < byDifficulty.length; index++) {
        for (final entry in byDifficulty[index].entries) {
          lines.add('difficulty_$index,${entry.key},${entry.value}');
        }
      }
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Statistics CSV copied to clipboard.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export statistics: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Statistics'),
          actions: [
            IconButton(
              tooltip: 'Copy statistics CSV',
              onPressed: _export,
              icon: const Icon(Icons.file_download_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: FutureBuilder<Map<String, Object?>>(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _LoadError(error: snapshot.error!, onRetry: _reload);
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final result = snapshot.data!;
              final overall =
                  Map<String, Object?>.from(result['overall']! as Map);
              final byMode =
                  (result['by_mode']! as List).cast<Map<String, Object?>>();
              final byDifficulty = (result['by_difficulty']! as List)
                  .cast<Map<String, Object?>>();
              final dailyDates =
                  (result['daily_dates']! as List).cast<String>();
              final recentWins =
                  (result['recent_wins']! as List).cast<Map<String, Object?>>();

              return LayoutBuilder(
                builder: (context, constraints) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: SudokuSizes.maximumContentWidth + 160,
                    ),
                    child: ListView(
                      padding: const EdgeInsets.all(SudokuSpacing.lg),
                      children: [
                        _pageIntro(context),
                        const SizedBox(height: SudokuSpacing.md),
                        _overview(context, overall),
                        const SizedBox(height: SudokuSpacing.xl),
                        _breakdownSection(
                          context,
                          title: 'By board size',
                          subtitle:
                              'Outcomes across Mini, Compact and Classic.',
                          rows: byMode,
                          labels: const ['Mini', 'Compact', 'Classic'],
                        ),
                        const SizedBox(height: SudokuSpacing.lg),
                        _breakdownSection(
                          context,
                          title: 'By difficulty',
                          subtitle:
                              'Outcomes across all four difficulty levels.',
                          rows: byDifficulty,
                          labels: const ['Easy', 'Medium', 'Hard', 'Expert'],
                        ),
                        const SizedBox(height: SudokuSpacing.xl),
                        _chartSection(
                          context,
                          title: 'Wins by difficulty',
                          subtitle: 'Completed wins grouped by difficulty.',
                          rows: _chartRows(byDifficulty),
                          labels: const ['Easy', 'Medium', 'Hard', 'Expert'],
                        ),
                        const SizedBox(height: SudokuSpacing.md),
                        _chartSection(
                          context,
                          title: 'Wins by board size',
                          subtitle: 'Completed wins grouped by mode.',
                          rows: _chartRows(byMode),
                          labels: const ['Mini', 'Compact', 'Classic'],
                        ),
                        const SizedBox(height: SudokuSpacing.xl),
                        _calendarSection(context, dailyDates.toSet()),
                        const SizedBox(height: SudokuSpacing.xl),
                        _recentSection(context, recentWins),
                        const SizedBox(height: SudokuSpacing.xl),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _pageIntro(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: SudokuSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your progress',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: SudokuSpacing.xs),
            Text(
              'A summary of finished games and daily challenges saved on this device.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );

  Widget _overview(BuildContext context, Map<String, Object?> overall) {
    final wins = overall['games_won']! as int;
    final losses = overall['games_lost']! as int;
    final decisiveGames = wins + losses;
    final winRate = (overall['win_rate']! as num).toDouble();
    final metrics = [
      _Metric('Played', '${overall['games_played']}', Icons.sports_esports),
      _Metric('Won', '$wins', Icons.emoji_events_outlined),
      _Metric('Lost', '$losses', Icons.close_rounded),
      _Metric('Abandoned', '${overall['games_abandoned']}', Icons.exit_to_app),
      _Metric(
        'Win rate',
        decisiveGames == 0 ? '—' : '${(winRate * 100).toStringAsFixed(1)}%',
        Icons.percent_rounded,
      ),
      _Metric(
        'Avg. completion',
        _duration(overall['average_seconds'] as int?),
        Icons.schedule_rounded,
      ),
      _Metric(
        'Best time',
        _duration(overall['best_seconds'] as int?),
        Icons.bolt_rounded,
      ),
      _Metric(
          'Hints used', '${overall['hints_used']}', Icons.lightbulb_outline),
      _Metric('Mistakes', '${overall['mistakes_made']}', Icons.error_outline),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'Overview'),
        const SizedBox(height: SudokuSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 600
                ? 3
                : constraints.maxWidth >= 380
                    ? 2
                    : 2;
            final spacing = SudokuSpacing.sm;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: metrics
                  .map((metric) => SizedBox(width: width, child: metric))
                  .toList(growable: false),
            );
          },
        ),
        const SizedBox(height: SudokuSpacing.sm),
        AppCard(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(
            horizontal: SudokuSpacing.md,
            vertical: SudokuSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: SudokuSpacing.md),
              Expanded(
                child: Text(
                  'Daily streak',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              _streakValue(
                  context, 'Current', overall['current_streak']! as int),
              const SizedBox(width: SudokuSpacing.lg),
              _streakValue(
                  context, 'Longest', overall['longest_streak']! as int),
            ],
          ),
        ),
        const SizedBox(height: SudokuSpacing.xs),
        Text(
          'Win rate excludes abandoned games. Completion times are calculated from wins.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _streakValue(BuildContext context, String label, int value) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$value', style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );

  Widget _breakdownSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required List<Map<String, Object?>> rows,
    required List<String> labels,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context, title),
          const SizedBox(height: SudokuSpacing.xs),
          Text(subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )),
          const SizedBox(height: SudokuSpacing.sm),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: SudokuSpacing.xs),
            child: Column(
              children: [
                for (var index = 0; index < labels.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: SudokuSpacing.lg,
                      endIndent: SudokuSpacing.lg,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  _OutcomeRow(label: labels[index], row: rows[index]),
                ],
              ],
            ),
          ),
        ],
      );

  Widget _chartSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required List<Map<String, Object?>> rows,
    required List<String> labels,
  }) {
    final wins = rows.fold<int>(
      0,
      (sum, row) => sum + (row['games']! as int),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, title),
        const SizedBox(height: SudokuSpacing.xs),
        Text(subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                )),
        const SizedBox(height: SudokuSpacing.sm),
        if (wins == 0)
          const _EmptyState(
            icon: Icons.bar_chart_rounded,
            title: 'No wins to chart yet',
            message: 'Completed wins will appear here.',
          )
        else
          AppCard(
            padding: const EdgeInsets.fromLTRB(
              SudokuSpacing.md,
              SudokuSpacing.md,
              SudokuSpacing.lg,
              SudokuSpacing.sm,
            ),
            child: SizedBox(
              height: 210,
              child: _CategoryChart(rows: rows, labels: labels),
            ),
          ),
      ],
    );
  }

  Widget _calendarSection(BuildContext context, Set<String> dailyDates) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context, 'Daily challenge history'),
          const SizedBox(height: SudokuSpacing.xs),
          Text(
            'Completed days contribute to your current and longest streak.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          _DailyCalendar(
            month: calendarMonth,
            completedDates: dailyDates,
            onPrevious: () => setState(() => calendarMonth =
                DateTime(calendarMonth.year, calendarMonth.month - 1)),
            onNext: () => setState(() => calendarMonth =
                DateTime(calendarMonth.year, calendarMonth.month + 1)),
          ),
        ],
      );

  Widget _recentSection(
          BuildContext context, List<Map<String, Object?>> recentWins) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context, 'Recent wins'),
          const SizedBox(height: SudokuSpacing.xs),
          Text(
            'Most recently completed winning games.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          if (recentWins.isEmpty)
            const _EmptyState(
              icon: Icons.sports_esports_outlined,
              title: 'No completed games yet',
              message: 'Finish a puzzle and your result will appear here.',
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: SudokuSpacing.xs),
              child: Column(
                children: [
                  for (var index = 0;
                      index < recentWins.take(10).length;
                      index++) ...[
                    if (index > 0)
                      Divider(
                        height: 1,
                        indent: SudokuSpacing.lg,
                        endIndent: SudokuSpacing.lg,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    _RecentWin(row: recentWins[index]),
                  ],
                ],
              ),
            ),
        ],
      );

  Widget _sectionTitle(BuildContext context, String title) => Text(
        title,
        style: Theme.of(context).textTheme.titleLarge,
      );

  List<Map<String, Object?>> _chartRows(List<Map<String, Object?>> breakdown) =>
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
  const _Metric(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(SudokuSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: SudokuSpacing.xs),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge),
            Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      );
}

class _OutcomeRow extends StatelessWidget {
  const _OutcomeRow({required this.label, required this.row});

  final String label;
  final Map<String, Object?> row;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SudokuSpacing.lg,
        vertical: SudokuSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child:
                    Text(label, style: Theme.of(context).textTheme.titleSmall),
              ),
              Text('${row['played']} played',
                  style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: SudokuSpacing.sm),
          Wrap(
            spacing: SudokuSpacing.xs,
            runSpacing: SudokuSpacing.xs,
            children: [
              _CountPill(
                  label: 'Won',
                  count: row['won']! as int,
                  foreground: colors.primary,
                  background: colors.primaryContainer),
              _CountPill(
                  label: 'Lost',
                  count: row['lost']! as int,
                  foreground: colors.error,
                  background: colors.errorContainer),
              _CountPill(
                  label: 'Abandoned',
                  count: row['abandoned']! as int,
                  foreground: colors.onSurfaceVariant,
                  background: colors.surfaceContainerHigh),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.label,
    required this.count,
    required this.foreground,
    required this.background,
  });

  final String label;
  final int count;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: SudokuSpacing.sm,
          vertical: SudokuSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(SudokuRadii.circular),
        ),
        child: Text(
          '$label $count',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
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
    final maxY = (maxCount + 1).ceilToDouble();
    final colors = Theme.of(context).colorScheme;

    return BarChart(
      BarChartData(
        maxY: maxY,
        barGroups: [
          for (var index = 0; index < counts.length; index++)
            BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: counts[index],
                  color: colors.primary,
                  width: labels.length == 3 ? 30 : 22,
                  borderRadius: BorderRadius.circular(SudokuRadii.compact),
                ),
              ],
            ),
        ],
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: maxY <= 5 ? 1 : (maxY / 4).ceilToDouble(),
              getTitlesWidget: (value, _) => Text(
                value.toInt().toString(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              getTitlesWidget: (value, _) {
                final index = value.toInt();
                if (index < 0 || index >= labels.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: SudokuSpacing.xs),
                  child: Text(
                    labels[index],
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: colors.outlineVariant,
            strokeWidth: SudokuBorders.hairline,
          ),
        ),
      ),
    );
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
    final today = DateTime(now.year, now.month, now.day);
    final isCurrentMonth = month.year == now.year && month.month == now.month;
    const weekdays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
    final colors = Theme.of(context).colorScheme;

    return AppCard(
      padding: const EdgeInsets.all(SudokuSpacing.md),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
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
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              for (final weekday in weekdays)
                Expanded(
                  child: Center(
                    child: Text(weekday,
                        style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
            ],
          ),
          const SizedBox(height: SudokuSpacing.xs),
          GridView.count(
            crossAxisCount: 7,
            mainAxisSpacing: SudokuSpacing.xxs,
            crossAxisSpacing: SudokuSpacing.xxs,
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
              final isToday = date == today;
              final isPast = date.isBefore(today);
              final background = completed
                  ? colors.primaryContainer
                  : isPast
                      ? colors.surfaceContainerHigh
                      : null;
              final foreground =
                  completed ? colors.onPrimaryContainer : colors.onSurface;
              final status = completed
                  ? 'daily challenge completed'
                  : isToday
                      ? 'today, challenge not completed'
                      : isPast
                          ? 'daily challenge not completed'
                          : 'challenge not yet available';
              return Semantics(
                label: '$key, $status',
                child: Container(
                  margin: const EdgeInsets.all(SudokuSpacing.xxs),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: background,
                    border: isToday
                        ? Border.all(color: colors.primary, width: 2)
                        : isPast && !completed
                            ? Border.all(color: colors.outlineVariant)
                            : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$day',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: foreground,
                          fontWeight: completed || isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: SudokuSpacing.md,
            runSpacing: SudokuSpacing.xs,
            children: [
              _CalendarLegend(
                color: colors.primaryContainer,
                label: 'Completed',
              ),
              _CalendarLegend(
                color: colors.surfaceContainerHigh,
                label: 'Not completed',
              ),
              _CalendarLegend(
                color: colors.surface,
                label: 'Today',
                border: colors.primary,
              ),
            ],
          ),
        ],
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

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend({
    required this.color,
    required this.label,
    this.border,
  });

  final Color color;
  final Color? border;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: border == null ? null : Border.all(color: border!),
            ),
          ),
          const SizedBox(width: SudokuSpacing.xs),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );
}

class _RecentWin extends StatelessWidget {
  const _RecentWin({required this.row});

  final Map<String, Object?> row;

  @override
  Widget build(BuildContext context) {
    final completedAt = DateTime.parse(row['completed_at']! as String)
        .toLocal()
        .toString()
        .substring(0, 16);
    return ListTile(
      leading: Icon(Icons.check_circle_outline_rounded,
          color: Theme.of(context).colorScheme.primary),
      title: Text(
        '${_StatisticsScreenState._mode(row['mode']! as int)} · ${_StatisticsScreenState._difficulty(row['difficulty']! as int)}',
      ),
      subtitle: Text(completedAt),
      trailing: Text(
        _StatisticsScreenState._duration(row['seconds']! as int),
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => AppCard(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Row(
          children: [
            Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: SudokuSpacing.xxs),
                  Text(message, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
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
              Icon(Icons.query_stats_outlined,
                  size: 36, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: SudokuSpacing.md),
              Text('Statistics could not be loaded.',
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
