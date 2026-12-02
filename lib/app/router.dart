import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/home/new_game_screen.dart';
import '../features/home/saved_games_screen.dart';
import '../features/daily_challenge/daily_challenge_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/statistics/statistics_screen.dart';
import '../features/algorithm_lab/algorithm_lab_screen.dart';
import '../features/custom_puzzle/custom_puzzle_screen.dart';
import '../features/achievements/achievements_screen.dart';
import '../features/learning/learning_mode_screen.dart';
import '../features/sudoku/domain/models/sudoku_puzzle.dart';
import '../features/sudoku/presentation/screens/game_screen.dart';

final appRouter = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
    GoRoute(
        path: '/new-game', builder: (context, state) => const NewGameScreen()),
    GoRoute(
        path: '/daily',
        builder: (context, state) => const DailyChallengeScreen()),
    GoRoute(
        path: '/game',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is SudokuPuzzle) {
            return GameScreen(puzzle: extra);
          }
          if (extra is GameLaunch) {
            return GameScreen(puzzle: extra.puzzle, dailyDate: extra.dailyDate);
          }
          if (extra is Map<String, Object?>) {
            return GameScreen.restore(extra);
          }
          return const Scaffold(
              body: Center(child: Text('Game data was not provided.')));
        }),
    GoRoute(
        path: '/settings', builder: (context, state) => const SettingsScreen()),
    GoRoute(
        path: '/statistics',
        builder: (context, state) => const StatisticsScreen()),
    GoRoute(
        path: '/algorithm-lab',
        builder: (context, state) => const AlgorithmLabScreen()),
    GoRoute(
        path: '/custom-puzzle',
        builder: (context, state) => const CustomPuzzleScreen()),
    GoRoute(
        path: '/achievements',
        builder: (context, state) => const AchievementsScreen()),
    GoRoute(
        path: '/learning',
        builder: (context, state) => const LearningModeScreen()),
    GoRoute(
        path: '/saved-games',
        builder: (context, state) => const SavedGamesScreen()),
  ],
);
