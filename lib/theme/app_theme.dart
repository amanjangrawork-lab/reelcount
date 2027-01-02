import 'package:material_ui/material_ui.dart';

/// Colours from the original React Native theme.
abstract final class AppColors {
  static const background = Color(0xFFF8FAFC);
  static const card = Color(0xFFFFFFFF);
  static const text = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const accent = Color(0xFF15803D);
  static const border = Color(0xFFE2E8F0);
  static const chart = Color(0xFF0369A1);
  static const underlay = Color(0xFFF1F5F9);
  static const danger = Color(0xFFB91C1C);
  static const onAccent = Color(0xFFFFFFFF);
  static const warningBackground = Color(0xFFFEF3C7);
  static const warningText = Color(0xFF92400E);
  static const successBackground = Color(0xFFECFDF5);
  static const successText = Color(0xFF065F46);
  static const successSoft = Color(0xFFDCFCE7);
}

/// Spacing scale. Use these instead of raw numbers.
abstract final class Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Corner radii used by cards and buttons.
abstract final class Radii {
  static const double button = 14;
  static const double card = 18;
  static const double hero = 20;
  static const double small = 12;
}

/// Shown in the Settings footer. Keep in step with `version` in pubspec.yaml.
const String appVersion = '0.2.4';

/// Product limit range. The slider and the native layer share these.
const int minLimit = 10;
const int maxLimit = 500;
const int limitStep = 10;

/// Clamps a number into the 10..500 limit range used by the slider.
int clampLimit(num value) => value.round().clamp(minLimit, maxLimit);

/// Mood label for a day's count: colour, word and emoji.
///
/// The word and the emoji carry the meaning too, so colour is never the only
/// signal.
class BrainState {
  const BrainState(this.color, this.label, this.emoji);

  final Color color;
  final String label;
  final String emoji;
}

/// Brain state brackets from the product spec.
BrainState brainState(int total) {
  if (total <= 50) return const BrainState(AppColors.accent, 'Calm', '🟢');
  if (total <= 100) {
    return const BrainState(Color(0xFFA16207), 'Warming up', '🟡');
  }
  if (total <= 200) {
    return const BrainState(Color(0xFFC2410C), 'Heavy', '🟠');
  }
  return const BrainState(AppColors.danger, 'Scroll overload', '🔴');
}

const List<Color> chartPalette = [
  Color(0xFF15803D),
  Color(0xFF0369A1),
  Color(0xFFC2410C),
  Color(0xFF7E22CE),
  Color(0xFFB91C1C),
  Color(0xFF0F766E),
];

ThemeData buildTheme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      primary: AppColors.accent,
      surface: AppColors.card,
      error: AppColors.danger,
    ),
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.text,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// White rounded card used by every screen.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Amber notice at the top of a screen.
class WarningBanner extends StatelessWidget {
  const WarningBanner(this.message, {super.key, this.onRetry});

  final String message;

  /// Shows a Retry button when set.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: Spacing.md),
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.warningBackground,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.warningText,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text(
                'Retry',
                style: TextStyle(
                  color: AppColors.warningText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Full-width green button. A null [onPressed] disables it.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        disabledBackgroundColor: AppColors.accent.withValues(alpha: 0.4),
        padding: const EdgeInsets.symmetric(vertical: Spacing.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.button),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.onAccent,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
