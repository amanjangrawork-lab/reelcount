import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Card that explains one Android permission and opens its settings.
///
/// The tick is paired with text, so state is never shown by colour alone.
class PermissionCard extends StatelessWidget {
  const PermissionCard({
    super.key,
    required this.title,
    required this.description,
    required this.granted,
    required this.actionLabel,
    required this.onPressed,
  });

  final String title;
  final String description;
  final bool granted;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  granted ? '✅' : '⬜️',
                  semanticsLabel: granted ? 'Enabled' : 'Not enabled',
                  style: const TextStyle(fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              description,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: Spacing.md),
            Material(
              color: granted ? AppColors.successSoft : AppColors.underlay,
              borderRadius: BorderRadius.circular(Radii.small),
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.small),
                onTap: onPressed,
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    vertical: Spacing.sm,
                    horizontal: Spacing.md,
                  ),
                  child: Text(
                    granted ? 'Enabled — open settings again' : actionLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
