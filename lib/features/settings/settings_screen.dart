import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/design_tokens.dart';
import '../../data/database/local_database.dart';
import '../../data/repositories/sudoku_repository.dart';
import 'accent_color_picker.dart';
import 'game_settings.dart';
import 'theme_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _save(BuildContext context, String key, Object? value) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (value == null) {
        await preferences.remove(key);
      } else if (value is bool) {
        await preferences.setBool(key, value);
      } else if (value is int) {
        await preferences.setInt(key, value);
      } else if (value is String) {
        await preferences.setString(key, value);
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
            SnackBar(content: Text('Could not save setting: $error')));
    }
  }

  Future<void> _setGameSetting({
    required BuildContext context,
    required WidgetRef ref,
    required GameSettings next,
    required String key,
    required Object? value,
  }) async {
    ref.read(gameSettingsProvider.notifier).state = next;
    await _save(context, key, value);
  }

  Future<void> _confirmDataAction(BuildContext context, String title,
      String message, Future<void> Function() action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await action();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$title completed.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not complete $title: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gameSettingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final accentColor = ref.watch(accentColorProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverAppBar(
              pinned: true,
              titleSpacing: SudokuSpacing.lg,
              title: const Text('Control room'),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: SudokuSpacing.sm),
                  child: IconButton(
                    tooltip: 'Close settings',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                SudokuSpacing.lg,
                SudokuSpacing.sm,
                SudokuSpacing.lg,
                SudokuSpacing.section,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _SettingsHero(accentColor: accentColor),
                  const SizedBox(height: SudokuSpacing.xl),
                  _SectionHeading(
                    eyebrow: 'LOOK & FEEL',
                    title: 'Make the board yours',
                    subtitle: 'Your choices shape every puzzle you play.',
                    color: accentColor,
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  _AppearancePanel(
                    selectedMode: themeMode,
                    accentColor: accentColor,
                    onModeSelected: (mode) async {
                      ref.read(themeModeProvider.notifier).state = mode;
                      await _save(context, 'theme_mode', mode.name);
                    },
                    onAccentSelected: () async {
                      final color = await showAccentColorPicker(
                        context: context,
                        initialColor: accentColor,
                      );
                      if (color == null || !context.mounted) return;
                      ref.read(accentColorProvider.notifier).state = color;
                      await _save(context, 'accent_color', color.toARGB32());
                    },
                  ),
                  const SizedBox(height: SudokuSpacing.xl),
                  _SectionHeading(
                    eyebrow: 'PLAY STYLE',
                    title: 'Tune your solving flow',
                    subtitle: 'Small changes, a calmer game.',
                    color: accentColor,
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  _SettingsPanel(
                    children: [
                      _PreferenceRow(
                        icon: Icons.grid_3x3_rounded,
                        title: 'Calculated candidates',
                        subtitle: 'Show legal values in empty cells.',
                        value: settings.showCandidates,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(showCandidates: value),
                          key: 'show_candidates',
                          value: value,
                        ),
                      ),
                      _PreferenceRow(
                        icon: Icons.auto_fix_high_rounded,
                        title: 'Smart notes',
                        subtitle: 'Remove entered digits from peer notes.',
                        value: settings.automaticNotes,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(automaticNotes: value),
                          key: 'automatic_notes',
                          value: value,
                        ),
                      ),
                      _PreferenceRow(
                        icon: Icons.dialpad_rounded,
                        title: 'Show number pad',
                        subtitle: 'Keep the 1–9 keypad visible during play.',
                        value: settings.showNumberPad,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(showNumberPad: value),
                          key: 'show_number_pad',
                          value: value,
                        ),
                      ),
                      if (!settings.showNumberPad) const _SwipeEntryDemo(),
                      _PreferenceRow(
                        icon: Icons.code_rounded,
                        title: 'Developer mode',
                        subtitle:
                            'Show solving internals on large desktop windows only.',
                        value: settings.developerMode,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(developerMode: value),
                          key: 'developer_mode',
                          value: value,
                        ),
                      ),
                      _PreferenceRow(
                        icon: Icons.timer_outlined,
                        title: 'Focus timer',
                        subtitle: 'Track time while you solve.',
                        value: settings.timerEnabled,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(timerEnabled: value),
                          key: 'timer_enabled',
                          value: value,
                        ),
                      ),
                      _MistakeLimitRow(
                        value: settings.mistakeLimit,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(
                            mistakeLimit: value,
                            clearMistakeLimit: value == null,
                          ),
                          key: 'mistake_limit',
                          value: value,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SudokuSpacing.xl),
                  _SectionHeading(
                    eyebrow: 'CLARITY',
                    title: 'Keep the grid readable',
                    subtitle: 'Feedback that stays out of your way.',
                    color: accentColor,
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  _SettingsPanel(
                    children: [
                      _PreferenceRow(
                        icon: Icons.warning_amber_rounded,
                        title: 'Conflict glow',
                        subtitle: 'Mark duplicate values immediately.',
                        value: settings.highlightMistakes,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(highlightMistakes: value),
                          key: 'highlight_mistakes',
                          value: value,
                        ),
                      ),
                      _PreferenceRow(
                        icon: Icons.volume_up_outlined,
                        title: 'Sound effects',
                        subtitle: 'Play a subtle click for actions.',
                        value: settings.soundEffects,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(soundEffects: value),
                          key: 'sound_effects',
                          value: value,
                        ),
                      ),
                      _PreferenceRow(
                        icon: Icons.vibration_rounded,
                        title: 'Haptic feedback',
                        subtitle: 'A light pulse when you tap the board.',
                        value: settings.hapticFeedback,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(hapticFeedback: value),
                          key: 'haptic_feedback',
                          value: value,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SudokuSpacing.xl),
                  _SectionHeading(
                    eyebrow: 'YOUR DATA',
                    title: 'Keep control',
                    subtitle: 'Everything stays local and offline.',
                    color: accentColor,
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  _SettingsPanel(
                    children: [
                      _ActionRow(
                        icon: Icons.bookmarks_outlined,
                        title: 'Clear saved games',
                        subtitle: 'Remove unfinished games only.',
                        actionLabel: 'Clear',
                        onPressed: () => _confirmDataAction(
                          context,
                          'Clear saved games',
                          'This removes all unfinished games. Completed statistics stay intact.',
                          () => SudokuRepository(LocalDatabase.instance)
                              .clearSavedGames(),
                        ),
                      ),
                      _ActionRow(
                        icon: Icons.delete_sweep_outlined,
                        title: 'Reset progress',
                        subtitle:
                            'Delete games, statistics, and daily history.',
                        actionLabel: 'Reset',
                        destructive: true,
                        onPressed: () => _confirmDataAction(
                          context,
                          'Reset progress',
                          'This permanently deletes all local Sudoku progress.',
                          () => SudokuRepository(LocalDatabase.instance)
                              .resetProgress(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SudokuSpacing.xl),
                  _AboutCard(accentColor: accentColor),
                  const SizedBox(height: SudokuSpacing.xl),
                  Center(
                    child: Text(
                      'SUDOKU MASTER  •  OFFLINE BY DESIGN',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.4,
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsHero extends StatelessWidget {
  const _SettingsHero({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.92, end: 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          alignment: Alignment.topCenter,
          child: child,
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 194),
          padding: const EdgeInsets.all(SudokuSpacing.xl),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SudokuRadii.sheet),
            gradient: LinearGradient(
              colors: [
                Color.alphaBlend(accentColor.withValues(alpha: 0.42),
                    Theme.of(context).colorScheme.surfaceContainerHigh),
                Theme.of(context).colorScheme.surfaceContainerLow,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: accentColor.withValues(alpha: 0.45)),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -12,
                top: -30,
                child: _OrbitGrid(color: accentColor),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: SudokuSpacing.sm,
                        vertical: SudokuSpacing.xs),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(SudokuRadii.circular),
                    ),
                    child: Text(
                      'PLAYER PROFILE',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: accentColor,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                    ),
                  ),
                  const SizedBox(height: SudokuSpacing.md),
                  Text('Shape your perfect solve',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: SudokuSpacing.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 310),
                    child: Text(
                      'A quiet control room for the way you think, tap, and play.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}

class _OrbitGrid extends StatelessWidget {
  const _OrbitGrid({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        height: 150,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.18)),
              ),
            ),
            Container(
              width: 102,
              height: 102,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
            ),
            Icon(Icons.grid_4x4_rounded,
                size: 56, color: color.withValues(alpha: 0.7)),
          ],
        ),
      );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 48,
            margin: const EdgeInsets.only(right: SudokuSpacing.md),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(SudokuRadii.circular),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(eyebrow,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: color,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w800,
                        )),
                const SizedBox(height: SudokuSpacing.xxs),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                Text(subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )),
              ],
            ),
          ),
        ],
      );
}

class _AppearancePanel extends StatelessWidget {
  const _AppearancePanel({
    required this.selectedMode,
    required this.accentColor,
    required this.onModeSelected,
    required this.onAccentSelected,
  });

  final AppThemeMode selectedMode;
  final Color accentColor;
  final ValueChanged<AppThemeMode> onModeSelected;
  final VoidCallback onAccentSelected;

  @override
  Widget build(BuildContext context) => _SurfacePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Choose a mood',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: SudokuSpacing.md),
            Wrap(
              spacing: SudokuSpacing.sm,
              runSpacing: SudokuSpacing.sm,
              children: AppThemeMode.values
                  .map((mode) => _ThemeTile(
                        mode: mode,
                        selected: mode == selectedMode,
                        onTap: () => onModeSelected(mode),
                      ))
                  .toList(growable: false),
            ),
            const SizedBox(height: SudokuSpacing.lg),
            _AccentPreview(color: accentColor, onTap: onAccentSelected),
          ],
        ),
      );
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile(
      {required this.mode, required this.selected, required this.onTap});

  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  String get label => switch (mode) {
        AppThemeMode.amoled => 'AMOLED black',
        AppThemeMode.system => 'System',
        AppThemeMode.light => 'Light',
        AppThemeMode.dark => 'Dark',
      };

  IconData get icon => switch (mode) {
        AppThemeMode.amoled => Icons.brightness_2_outlined,
        AppThemeMode.system => Icons.brightness_auto_outlined,
        AppThemeMode.light => Icons.wb_sunny_outlined,
        AppThemeMode.dark => Icons.nightlight_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SudokuRadii.control),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          width: 116,
          padding: const EdgeInsets.all(SudokuSpacing.md),
          decoration: BoxDecoration(
            color:
                selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(SudokuRadii.control),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Icon(icon,
                    key: ValueKey(selected),
                    color: selected ? scheme.primary : scheme.onSurfaceVariant),
              ),
              const SizedBox(height: SudokuSpacing.sm),
              Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: SudokuSpacing.xs),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: selected ? 28 : 8,
                height: 3,
                decoration: BoxDecoration(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(SudokuRadii.circular),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentPreview extends StatelessWidget {
  const _AccentPreview({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : Colors.black;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(SudokuRadii.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SudokuRadii.control),
        child: Padding(
          padding: const EdgeInsets.all(SudokuSpacing.md),
          child: Row(
            children: [
              Icon(Icons.color_lens_outlined, color: foreground),
              const SizedBox(width: SudokuSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Accent energy',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: foreground)),
                    Text('Tap to tune your highlight color.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: foreground.withValues(alpha: 0.82))),
                  ],
                ),
              ),
              SizedBox(
                width: 78,
                child: TextButton(
                  onPressed: onTap,
                  style: TextButton.styleFrom(foregroundColor: foreground),
                  child: const Text('Choose'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _SurfacePanel(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              children[index],
              if (index < children.length - 1)
                Divider(
                  height: 1,
                  indent: 72,
                  endIndent: SudokuSpacing.lg,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          ],
        ),
      );
}

class _SurfacePanel extends StatelessWidget {
  const _SurfacePanel(
      {required this.child,
      this.padding = const EdgeInsets.all(SudokuSpacing.md)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(SudokuRadii.card),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: child,
      );
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: SudokuSpacing.lg, vertical: SudokuSpacing.md),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: value
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(SudokuRadii.control),
              ),
              child: Icon(icon,
                  color: value ? scheme.primary : scheme.onSurfaceVariant),
            ),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: SudokuSpacing.xxs),
                  Text(subtitle,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: SudokuSpacing.sm),
            Switch.adaptive(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _SwipeEntryDemo extends StatefulWidget {
  const _SwipeEntryDemo();

  @override
  State<_SwipeEntryDemo> createState() => _SwipeEntryDemoState();
}

class _SwipeEntryDemoState extends State<_SwipeEntryDemo> {
  Offset? _start;
  Offset? _latest;
  int digit = 5;

  void _finish(DragEndDetails details) {
    final start = _start;
    final latest = _latest;
    _start = null;
    _latest = null;
    if (start == null || latest == null) return;
    final delta = latest - start;
    final distance = delta.distance;
    if (distance < 22) {
      setState(() => digit = 5);
      return;
    }
    final horizontal =
        delta.dx.abs() < distance * .3 ? 0 : delta.dx.sign.toInt();
    final vertical = delta.dy.abs() < distance * .3 ? 0 : delta.dy.sign.toInt();
    setState(() => digit = (vertical + 1) * 3 + (horizontal + 1) + 1);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          SudokuSpacing.lg, 0, SudokuSpacing.lg, SudokuSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(SudokuSpacing.md),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: .32),
          borderRadius: BorderRadius.circular(SudokuRadii.control),
          border: Border.all(color: scheme.primary.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Try swipe entry',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: SudokuSpacing.xxs),
                  Text(
                      'Drag from 5 in any direction. The selected digit appears here.',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: SudokuSpacing.xs),
                  Text('Selected: $digit',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                          )),
                ],
              ),
            ),
            GestureDetector(
              key: const ValueKey('settings-swipe-demo'),
              behavior: HitTestBehavior.opaque,
              onPanStart: (details) {
                _start = details.localPosition;
                _latest = details.localPosition;
              },
              onPanUpdate: (details) => _latest = details.localPosition,
              onPanEnd: _finish,
              child: SizedBox(
                width: 104,
                height: 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    for (final entry in const [
                      (Icons.north_west_rounded, Alignment(-.82, -.82)),
                      (Icons.north_rounded, Alignment(0, -1)),
                      (Icons.north_east_rounded, Alignment(.82, -.82)),
                      (Icons.west_rounded, Alignment(-1, 0)),
                      (Icons.east_rounded, Alignment(1, 0)),
                      (Icons.south_west_rounded, Alignment(-.82, .82)),
                      (Icons.south_rounded, Alignment(0, 1)),
                      (Icons.south_east_rounded, Alignment(.82, .82)),
                    ])
                      Align(
                        alignment: entry.$2,
                        child: Icon(entry.$1,
                            size: 14,
                            color: scheme.primary.withValues(alpha: .72)),
                      ),
                    Container(
                      width: 54,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary,
                      ),
                      child: Text('5',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: scheme.onPrimary,
                                    fontWeight: FontWeight.w800,
                                  )),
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
}

class _MistakeLimitRow extends StatelessWidget {
  const _MistakeLimitRow({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: SudokuSpacing.lg, vertical: SudokuSpacing.md),
        child: Row(
          children: [
            Icon(Icons.rule_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Mistake limit',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(
                      value == null
                          ? 'No limit'
                          : 'Game ends after $value mistakes.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            DropdownButton<int>(
              value: value ?? 0,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Off')),
                DropdownMenuItem(value: 3, child: Text('3')),
                DropdownMenuItem(value: 5, child: Text('5')),
                DropdownMenuItem(value: 10, child: Text('10')),
              ],
              onChanged: (selected) =>
                  onChanged(selected == 0 ? null : selected),
            ),
          ],
        ),
      );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : scheme.primary;
    return Padding(
      padding: const EdgeInsets.all(SudokuSpacing.lg),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: SudokuSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(subtitle,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: SudokuSpacing.sm),
          SizedBox(
            width: 96,
            child: OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(foregroundColor: color),
              child: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) => _SurfacePanel(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(SudokuRadii.control),
              ),
              child: Icon(Icons.grid_4x4_rounded, color: accentColor),
            ),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sudoku Master',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: SudokuSpacing.xs),
                  Text(
                      'Offline Sudoku for Mini 3×3, Compact 6×6, and Classic 9×9 boards. Built to make thinking feel good.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      );
}
