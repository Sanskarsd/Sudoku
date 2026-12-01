import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app.dart';
import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';
import 'game_settings.dart';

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
          SnackBar(content: Text('Could not save this setting: $error')),
        );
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gameSettingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(SudokuSpacing.lg),
              children: [
                Text('Make it yours',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: SudokuSpacing.xs),
                Text(
                  'Your preferences are saved on this device.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: SudokuSpacing.xl),
                _SettingsSection(
                  icon: Icons.palette_outlined,
                  title: 'Appearance',
                  subtitle: 'Choose how Sudoku Master looks.',
                  child: Wrap(
                    spacing: SudokuSpacing.sm,
                    runSpacing: SudokuSpacing.xs,
                    children: [
                      _ThemeChoice(
                        mode: ThemeMode.system,
                        selected: themeMode,
                        icon: Icons.brightness_auto_outlined,
                        onSelected: () => _setTheme(context, ref, ThemeMode.system),
                      ),
                      _ThemeChoice(
                        mode: ThemeMode.light,
                        selected: themeMode,
                        icon: Icons.light_mode_outlined,
                        onSelected: () => _setTheme(context, ref, ThemeMode.light),
                      ),
                      _ThemeChoice(
                        mode: ThemeMode.dark,
                        selected: themeMode,
                        icon: Icons.dark_mode_outlined,
                        onSelected: () => _setTheme(context, ref, ThemeMode.dark),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: SudokuSpacing.md),
                _SettingsSection(
                  icon: Icons.tune_rounded,
                  title: 'Gameplay',
                  subtitle: 'Control the assistance shown while solving.',
                  child: Column(
                    children: [
                      _PreferenceSwitch(
                        icon: Icons.grid_3x3_rounded,
                        title: 'Show calculated candidates',
                        subtitle: 'Display legal values in empty cells.',
                        value: settings.showCandidates,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(showCandidates: value),
                          key: 'show_candidates',
                          value: value,
                        ),
                      ),
                      const _SectionDivider(),
                      _PreferenceSwitch(
                        icon: Icons.auto_fix_high_outlined,
                        title: 'Remove notes after entry',
                        subtitle:
                            'Remove the entered digit from notes in peer cells.',
                        value: settings.automaticNotes,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(automaticNotes: value),
                          key: 'automatic_notes',
                          value: value,
                        ),
                      ),
                      const _SectionDivider(),
                      _PreferenceSwitch(
                        icon: Icons.timer_outlined,
                        title: 'Track elapsed time',
                        subtitle:
                            'When disabled, results are saved with a 0:00 time.',
                        value: settings.timerEnabled,
                        onChanged: (value) => _setGameSetting(
                          context: context,
                          ref: ref,
                          next: settings.copyWith(timerEnabled: value),
                          key: 'timer_enabled',
                          value: value,
                        ),
                      ),
                      const _SectionDivider(),
                      _MistakeLimit(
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
                ),
                const SizedBox(height: SudokuSpacing.md),
                _SettingsSection(
                  icon: Icons.visibility_outlined,
                  title: 'Board and highlighting',
                  subtitle: 'Choose how rule conflicts appear on the board.',
                  child: _PreferenceSwitch(
                    icon: Icons.warning_amber_rounded,
                    title: 'Highlight conflicts',
                    subtitle: 'Mark duplicate values in rows, columns and boxes.',
                    value: settings.highlightMistakes,
                    onChanged: (value) => _setGameSetting(
                      context: context,
                      ref: ref,
                      next: settings.copyWith(highlightMistakes: value),
                      key: 'highlight_mistakes',
                      value: value,
                    ),
                  ),
                ),
                const SizedBox(height: SudokuSpacing.md),
                _SettingsSection(
                  icon: Icons.accessibility_new_rounded,
                  title: 'Accessibility',
                  subtitle: 'Display support follows your device settings.',
                  child: const _InfoRow(
                    icon: Icons.text_fields_rounded,
                    title: 'Text size and display',
                    description:
                        'Text scaling follows Android accessibility settings. Controls use the app’s accessible touch targets.',
                  ),
                ),
                const SizedBox(height: SudokuSpacing.md),
                _SettingsSection(
                  icon: Icons.info_outline_rounded,
                  title: 'About',
                  subtitle: 'Sudoku Master',
                  child: const _InfoRow(
                    icon: Icons.grid_on_rounded,
                    title: 'Offline Sudoku',
                    description:
                        'Play Mini 3×3 Latin-square, Compact 6×6, and Classic 9×9 Sudoku. Your games and preferences stay on this device.',
                  ),
                ),
                const SizedBox(height: SudokuSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setTheme(
      BuildContext context, WidgetRef ref, ThemeMode mode) async {
    ref.read(themeModeProvider.notifier).state = mode;
    await _save(context, 'theme_mode', mode.name);
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: SudokuSpacing.sm),
              Expanded(
                child: Text(title,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ],
          ),
          const SizedBox(height: SudokuSpacing.xxs),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          const SizedBox(height: SudokuSpacing.sm),
          AppCard(
            padding: const EdgeInsets.all(SudokuSpacing.md),
            child: child,
          ),
        ],
      );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.mode,
    required this.selected,
    required this.icon,
    required this.onSelected,
  });

  final ThemeMode mode;
  final ThemeMode selected;
  final IconData icon;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => ChoiceChip(
        avatar: Icon(icon, size: 18),
        label: Text(switch (mode) {
          ThemeMode.system => 'System',
          ThemeMode.light => 'Light',
          ThemeMode.dark => 'Dark',
        }),
        selected: mode == selected,
        onSelected: (_) => onSelected(),
      );
}

class _PreferenceSwitch extends StatelessWidget {
  const _PreferenceSwitch({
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
  Widget build(BuildContext context) => SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      );
}

class _MistakeLimit extends StatelessWidget {
  const _MistakeLimit({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: SudokuSpacing.sm),
        child: Row(
          children: [
            Icon(Icons.rule_rounded,
                color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: SudokuSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Mistake limit',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: SudokuSpacing.xxs),
                  Text(
                    value == null
                        ? 'No limit'
                        : 'End the game after $value mistakes.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: SudokuSpacing.sm),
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

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) => Divider(
        height: 1,
        color: Theme.of(context).colorScheme.outlineVariant,
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: SudokuSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: SudokuSpacing.xs),
                Text(description,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      );
}
