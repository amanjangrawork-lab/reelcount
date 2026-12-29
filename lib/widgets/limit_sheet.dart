import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Bottom sheet for a quick limit change from the Today tab.
///
/// Pops with the chosen limit, or null when dismissed.
class LimitSheet extends StatefulWidget {
  const LimitSheet({super.key, required this.initialLimit});

  final int initialLimit;

  @override
  State<LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<LimitSheet> {
  late int _value = clampLimit(widget.initialLimit);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Daily limit'),
            Text(
              '$_value reels',
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 32,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            Slider(
              min: minLimit.toDouble(),
              max: maxLimit.toDouble(),
              divisions: (maxLimit - minLimit) ~/ limitStep,
              value: _value.toDouble(),
              activeColor: AppColors.accent,
              inactiveColor: AppColors.border,
              onChanged: (value) => setState(() => _value = value.round()),
              onChangeEnd: (value) =>
                  setState(() => _value = clampLimit(value)),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$minLimit',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                Text(
                  '$maxLimit',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            SizedBox(
              width: double.infinity,
              child: PrimaryButton(
                label: 'Save limit',
                onPressed: () => Navigator.of(context).pop(_value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
