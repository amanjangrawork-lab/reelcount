import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Big today counter with brain state, progress and the limit line.
class CounterCard extends StatelessWidget {
  const CounterCard({
    super.key,
    required this.total,
    required this.limit,
    required this.limitHit,
    required this.streak,
    required this.state,
    required this.onEditLimit,
  });

  final int total;
  final int limit;
  final bool limitHit;
  final int streak;
  final BrainState state;
  final VoidCallback onEditLimit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(Radii.hero),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Text(
            'REELS TODAY',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 14,
              letterSpacing: 0.5,
            ),
          ),
          // One spoken summary for the whole count block, so a screen reader
          // does not announce every intermediate animation value.
          Semantics(
            container: true,
            label:
                '$total reels today. ${state.label}. '
                'Daily limit $limit.',
            child: ExcludeSemantics(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: total.toDouble()),
                duration: const Duration(milliseconds: 450),
                builder: (context, value, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
                  child: Text(
                    '${value.round()}',
                    style: TextStyle(
                      color: state.color,
                      fontSize: 76,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: state.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Text(
                state.label,
                style: TextStyle(
                  color: state.color,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: limit > 0 ? (total / limit).clamp(0.0, 1.0) : 0,
              minHeight: 10,
              backgroundColor: AppColors.underlay,
              valueColor: AlwaysStoppedAnimation<Color>(state.color),
              semanticsLabel: '$total of $limit reels',
              semanticsValue:
                  '${limit > 0 ? ((total / limit) * 100).round().clamp(0, 100) : 0}%',
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Semantics(
            button: true,
            label: 'Change daily limit, currently $limit reels',
            child: InkWell(
              onTap: onEditLimit,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.sm,
                ),
                child: Text(
                  '$total of $limit daily limit · change',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
          if (streak > 0) ...[
            const SizedBox(height: Spacing.xs),
            Text(
              '🔥 $streak ${streak == 1 ? 'day' : 'days'} in a row under your '
              'limit',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.successText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (limitHit) ...[
            const SizedBox(height: Spacing.md),
            const Text(
              'Limit reached — ReelCount is stepping in.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
