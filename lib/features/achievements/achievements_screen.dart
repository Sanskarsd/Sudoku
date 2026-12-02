import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import '../../data/database/local_database.dart';
import '../../data/repositories/sudoku_repository.dart';

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  late Future<Map<String, Object?>> data;

  @override
  void initState() {
    super.initState();
    data = SudokuRepository(LocalDatabase.instance).progressSnapshot();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Achievements')),
        body: SafeArea(
          child: FutureBuilder<Map<String, Object?>>(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child:
                        Text('Could not load achievements: ${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final overall =
                  snapshot.data!['overall']! as Map<String, Object?>;
              final wins = (snapshot.data!['recent_wins']! as List)
                  .cast<Map<String, Object?>>();
              final best = overall['best_seconds'] as int?;
              final streak = overall['longest_streak']! as int;
              final achievements = [
                _Achievement(
                    'First Victory',
                    'Complete your first puzzle.',
                    Icons.emoji_events_outlined,
                    (overall['games_won']! as int) > 0),
                _Achievement(
                    'Perfect Game',
                    'Win without hints or mistakes.',
                    Icons.auto_awesome_outlined,
                    wins.any(
                        (win) => win['hints'] == 0 && win['mistakes'] == 0)),
                _Achievement(
                    'Five-Day Streak',
                    'Complete challenges five days in a row.',
                    Icons.local_fire_department_outlined,
                    streak >= 5),
                _Achievement(
                    'Speed Solver',
                    'Finish a puzzle in under one minute.',
                    Icons.bolt_outlined,
                    best != null && best < 60),
                _Achievement(
                    'Hard Mode Complete',
                    'Complete a hard or expert puzzle.',
                    Icons.workspace_premium_outlined,
                    wins.any((win) => (win['difficulty'] as int? ?? 0) >= 2)),
                _Achievement(
                    'Expert Challenge',
                    'Complete an expert puzzle.',
                    Icons.military_tech_outlined,
                    wins.any((win) => win['difficulty'] == 3)),
              ];
              return ListView(
                padding: const EdgeInsets.all(SudokuSpacing.lg),
                children: [
                  Text('Earned through real play',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: SudokuSpacing.xs),
                  Text(
                      'Achievements unlock from your saved completions and streaks.',
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: SudokuSpacing.lg),
                  ...achievements.map((achievement) => Padding(
                        padding:
                            const EdgeInsets.only(bottom: SudokuSpacing.sm),
                        child: AppCard(
                          child: ListTile(
                            leading: Icon(achievement.icon,
                                color: achievement.unlocked
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.outline),
                            title: Text(achievement.title),
                            subtitle: Text(achievement.description),
                            trailing: Icon(
                              achievement.unlocked
                                  ? Icons.check_circle
                                  : Icons.lock_outline,
                              color: achievement.unlocked
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            ),
                          ),
                        ),
                      )),
                ],
              );
            },
          ),
        ),
      );
}

class _Achievement {
  const _Achievement(this.title, this.description, this.icon, this.unlocked);

  final String title;
  final String description;
  final IconData icon;
  final bool unlocked;
}
