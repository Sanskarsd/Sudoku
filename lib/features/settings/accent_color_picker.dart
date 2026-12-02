import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/app_components.dart';

Future<Color?> showAccentColorPicker({
  required BuildContext context,
  required Color initialColor,
}) =>
    showDialog<Color>(
      context: context,
      builder: (context) =>
          _AccentColorPickerDialog(initialColor: initialColor),
    );

class _AccentColorPickerDialog extends StatefulWidget {
  const _AccentColorPickerDialog({required this.initialColor});

  final Color initialColor;

  @override
  State<_AccentColorPickerDialog> createState() =>
      _AccentColorPickerDialogState();
}

class _AccentColorPickerDialogState extends State<_AccentColorPickerDialog> {
  static const _presets = <(String, Color)>[
    ('Teal', Color(0xff80cbc4)),
    ('Blue', Color(0xff82b1ff)),
    ('Violet', Color(0xffb39ddb)),
    ('Rose', Color(0xfff48fb1)),
    ('Coral', Color(0xffff8a65)),
    ('Amber', Color(0xffffca28)),
    ('Green', Color(0xffa5d6a7)),
    ('Cyan', Color(0xff80deea)),
  ];

  late HSVColor _selected = HSVColor.fromColor(widget.initialColor);

  Color get _color => _selected.toColor();

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Accent color'),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _preview(context),
                const SizedBox(height: SudokuSpacing.lg),
                Text('Quick picks',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: SudokuSpacing.sm),
                Wrap(
                  spacing: SudokuSpacing.sm,
                  runSpacing: SudokuSpacing.xs,
                  children: _presets
                      .map(
                        (preset) => ChoiceChip(
                          avatar: CircleAvatar(
                            backgroundColor: preset.$2,
                            radius: 8,
                          ),
                          label: Text(preset.$1),
                          selected: _color.toARGB32() == preset.$2.toARGB32(),
                          onSelected: (_) => setState(
                            () => _selected = HSVColor.fromColor(preset.$2),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: SudokuSpacing.lg),
                Text('Fine tune',
                    style: Theme.of(context).textTheme.titleSmall),
                _ColorSlider(
                  label: 'Hue',
                  value: _selected.hue,
                  max: 360,
                  divisions: 36,
                  displayValue: '${_selected.hue.round()}°',
                  activeColor: _color,
                  onChanged: (value) => setState(
                    () => _selected = _selected.withHue(value),
                  ),
                ),
                _ColorSlider(
                  label: 'Saturation',
                  value: _selected.saturation,
                  max: 1,
                  divisions: 20,
                  displayValue: '${(_selected.saturation * 100).round()}%',
                  activeColor: _color,
                  onChanged: (value) => setState(
                    () => _selected = _selected.withSaturation(value),
                  ),
                ),
                _ColorSlider(
                  label: 'Brightness',
                  value: _selected.value,
                  max: 1,
                  divisions: 20,
                  displayValue: '${(_selected.value * 100).round()}%',
                  activeColor: _color,
                  onChanged: (value) => setState(
                    () => _selected = _selected.withValue(value),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(
              () => _selected = HSVColor.fromColor(
                _presets.first.$2,
              ),
            ),
            child: const Text('Reset'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          AppFilledButton(
            onPressed: () => Navigator.pop(context, _color),
            child: const Text('Use color'),
          ),
        ],
      );

  Widget _preview(BuildContext context) {
    final textColor =
        ThemeData.estimateBrightnessForColor(_color) == Brightness.dark
            ? Colors.white
            : Colors.black;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(SudokuSpacing.lg),
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(SudokuRadii.control),
      ),
      child: Row(
        children: [
          Icon(Icons.grid_on_rounded, color: textColor),
          const SizedBox(width: SudokuSpacing.md),
          Expanded(
            child: Text(
              'Preview your accent',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorSlider extends StatelessWidget {
  const _ColorSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.divisions,
    required this.displayValue,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final int divisions;
  final String displayValue;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(displayValue,
                  style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
          Slider(
            label: '$label $displayValue',
            value: value.clamp(0, max),
            max: max,
            divisions: divisions,
            activeColor: activeColor,
            onChanged: onChanged,
          ),
        ],
      );
}
