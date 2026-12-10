import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

class PlayerNotice extends StatelessWidget {
  const PlayerNotice({
    required this.text,
    required this.onTap,
    this.icon,
    super.key,
  });

  static const bottomInset = 75.0;

  final String text;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = ThemeUtils.theme.colorScheme;
    final label = Text(
      text,
      maxLines: icon == null ? null : 1,
      overflow: icon == null ? null : TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, color: colors.onSecondaryContainer),
    );
    const radius = BorderRadius.all(Radius.circular(6));
    return Material(
      color: colors.secondaryContainer.withValues(alpha: .8),
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: switch (icon) {
            final icon? => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: label),
                const SizedBox(width: 6),
                Icon(icon, size: 16, color: colors.onSecondaryContainer),
              ],
            ),
            null => label,
          },
        ),
      ),
    );
  }
}
