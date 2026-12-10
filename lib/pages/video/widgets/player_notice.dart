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

  static final _slide = Tween<Offset>(
    begin: const Offset(-1, 0),
    end: Offset.zero,
  );

  static Widget slideTransition(Animation<double> animation, Widget child) =>
      SlideTransition(position: animation.drive(_slide), child: child);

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

class AnimatedPlayerNotice extends StatefulWidget {
  const AnimatedPlayerNotice({required this.notice, super.key});

  final PlayerNotice? notice;

  @override
  State<AnimatedPlayerNotice> createState() => _AnimatedPlayerNoticeState();
}

class _AnimatedPlayerNoticeState extends State<AnimatedPlayerNotice> {
  bool _ready = true;

  @override
  void initState() {
    super.initState();
    if (widget.notice != null) {
      // AnimatedSwitcher shows its initial child without a transition.
      _ready = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _ready = true);
      });
    }
  }

  static Widget _transition(Widget child, Animation<double> animation) =>
      AnimatedBuilder(
        animation: animation,
        child: PlayerNotice.slideTransition(animation, child),
        builder: (context, child) => IgnorePointer(
          ignoring: animation.status == AnimationStatus.reverse,
          child: child,
        ),
      );

  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    alignment: Alignment.bottomLeft,
    children: [...previous, ?current],
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      // Match the AnimatedList duration used by the segment notices.
      duration: const Duration(milliseconds: 300),
      transitionBuilder: _transition,
      layoutBuilder: _layout,
      child: _ready ? widget.notice : null,
    ),
  );
}
