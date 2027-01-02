import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Round-cornered app icon. Falls back to the first letter when the native
/// side could not read the launcher icon.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.name, this.icon, this.size = 28});

  final String name;
  final Uint8List? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = icon;
    final radius = BorderRadius.circular(size * 0.26);

    if (bytes == null || bytes.isEmpty) {
      // Decorative next to the app name text, which carries the label.
      return ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.underlay,
            borderRadius: radius,
          ),
          child: Text(
            name.isEmpty ? '?' : name[0].toUpperCase(),
            style: TextStyle(
              color: AppColors.muted,
              fontSize: size * 0.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: radius,
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) =>
              Container(width: size, height: size, color: AppColors.underlay),
        ),
      ),
    );
  }
}
