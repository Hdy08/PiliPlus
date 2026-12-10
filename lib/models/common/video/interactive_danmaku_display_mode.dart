import 'package:PiliPlus/models/common/enum_with_label.dart';

enum InteractiveDanmakuDisplayMode implements EnumWithLabel {
  expanded('始终完整显示'),
  fullscreenOnly('仅全屏时完整显示'),
  minimized('始终最小化');

  const InteractiveDanmakuDisplayMode(this.label);

  @override
  final String label;

  bool shouldMinimize({required bool isFullScreen}) => switch (this) {
    expanded => false,
    fullscreenOnly => !isFullScreen,
    minimized => true,
  };
}
