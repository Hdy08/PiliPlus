import 'dart:math' show max;

import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/models/common/video/interactive_danmaku_display_mode.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/video/interactive_danmaku/model.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> get dmSettings => [
  const SwitchModel(
    title: '弹幕开关',
    subtitle: '是否展示弹幕',
    leading: Icon(CustomIcons.dm_settings),
    setKey: SettingBoxKey.enableShowDanmaku,
    defaultVal: true,
  ),
  SwitchModel(
    title: '启用点击弹幕',
    subtitle: PlatformUtils.isDesktop
        ? '鼠标悬停弹幕时显示操作气泡，移开后恢复，支持点赞、复制、举报等操作'
        : '点击弹幕悬停，支持点赞、复制、举报操作',
    leading: const Icon(Icons.touch_app),
    setKey: SettingBoxKey.enableTapDm,
    defaultVal: true,
  ),
  if (kDebugMode || PlatformUtils.isMobile)
    const SwitchModel(
      title: '双指双击开关弹幕',
      subtitle: '播放页双指双击屏幕快捷开启或关闭弹幕',
      leading: Icon(MdiIcons.gestureTwoDoubleTap),
      setKey: SettingBoxKey.enableTwoFingerDoubleTapDm,
      defaultVal: true,
    ),
  const NormalModel(
    title: '视频互动卡片',
    leading: Icon(Icons.interests_outlined),
    onTap: _showInteractiveDanmakuDialog,
  ),
  NormalModel(
    title: '弹幕行高',
    subtitle: '默认1.6',
    leading: const Icon(Icons.height),
    getTrailing: (theme) => Text(
      Pref.danmakuLineHeight.toString(),
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showDmHeightDialog,
  ),
  const SwitchModel(
    title: '显示会员彩色弹幕',
    leading: Icon(MdiIcons.gradientHorizontal),
    setKey: SettingBoxKey.showVipDanmaku,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '合并弹幕',
    subtitle: '合并一段时间内获取到的相同弹幕',
    leading: Icon(Icons.merge),
    setKey: SettingBoxKey.mergeDanmaku,
    defaultVal: false,
  ),
];

Future<void> _showInteractiveDanmakuDialog(
  BuildContext context,
  VoidCallback refresh,
) async {
  var selection = Pref.interactiveDanmaku;
  var displayMode = Pref.interactiveDanmakuDisplayMode;
  final result = await showDialog<(int, InteractiveDanmakuDisplayMode)>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('视频互动卡片'),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final type in InteractiveDanmakuType.values)
              CheckboxListTile(
                title: Text(type.label),
                secondary: Icon(type.icon),
                value: type.isEnabled(selection),
                onChanged: (_) => setState(() => selection ^= type.flag),
              ),
            const Divider(),
            PopupModel(
              title: '默认行为',
              leading: const Icon(Icons.picture_in_picture_outlined),
              value: () => displayMode,
              items: InteractiveDanmakuDisplayMode.values,
              onSelected: (value, refresh) {
                displayMode = value;
                refresh();
              },
            ).widget,
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, (selection, displayMode)),
            child: const Text('确定'),
          ),
        ],
      ),
    ),
  );
  if (result case (final flags, final mode)?) {
    final changes = {
      if (flags != Pref.interactiveDanmaku)
        SettingBoxKey.interactiveDanmaku: flags,
      if (mode != Pref.interactiveDanmakuDisplayMode)
        SettingBoxKey.interactiveDanmakuDisplayMode: mode.index,
    };
    if (changes.isNotEmpty) {
      await GStorage.setting.putAll(changes);
      if (context.mounted) refresh();
    }
  }
}

void _showDmHeightDialog(BuildContext context, VoidCallback setState) {
  String danmakuLineHeight = Pref.danmakuLineHeight.toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('弹幕行高'),
      content: TextFormField(
        autofocus: true,
        initialValue: danmakuLineHeight,
        keyboardType: const .numberWithOptions(decimal: true),
        onChanged: (value) => danmakuLineHeight = value,
        inputFormatters: FilteringText.decimal,
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = max(
                1.0,
                double.parse(danmakuLineHeight).toPrecision(1),
              );
              Get.back();
              await GStorage.setting.put(SettingBoxKey.danmakuLineHeight, val);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}
