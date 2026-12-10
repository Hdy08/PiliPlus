import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/models/common/video/interactive_danmaku_display_mode.dart';
import 'package:PiliPlus/pages/setting/models/dm_settings.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/popup_item.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/interactive_danmaku/model.dart';
import 'package:PiliPlus/pages/video/interactive_danmaku/overlay.dart';
import 'package:PiliPlus/pages/video/widgets/player_notice.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

class _Detail extends Fake implements VideoDetailController {}

class _Player extends Fake implements PlPlayerController {
  @override
  final videoFit = VideoFitType.contain.obs;

  @override
  final isFullScreen = false.obs;

  @override
  int positionInMilliseconds = 2000;

  ValueChanged<Duration>? _listener;

  @override
  void addPositionListener(ValueChanged<Duration> listener) =>
      _listener = listener;

  @override
  void removePositionListener(ValueChanged<Duration> listener) =>
      _listener = null;

  void seek(int position) {
    positionInMilliseconds = position;
    _listener?.call(Duration(milliseconds: position));
  }
}

class _Video extends Fake implements VideoController {
  @override
  final rect = ValueNotifier<Rect?>(const Rect.fromLTWH(0, 0, 640, 360));
}

class _Settings extends Fake implements Box<dynamic> {
  final _values = <dynamic, dynamic>{};

  void reset() => _values.clear();

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values[key] ?? defaultValue;

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async =>
      _values.addAll(entries);
}

void main() {
  final settings = _Settings();
  setUpAll(() {
    GStorage.setting = settings;
    ThemeUtils.themeMode = ThemeMode.light;
    ThemeUtils.lightTheme = ThemeData.light();
  });

  setUp(settings.reset);

  test('previous display choices are retained', () async {
    expect(
      Pref.interactiveDanmakuDisplayMode,
      InteractiveDanmakuDisplayMode.minimized,
    );
    await settings.putAll({SettingBoxKey.minimizeInteractiveDanmaku: false});
    expect(
      Pref.interactiveDanmakuDisplayMode,
      InteractiveDanmakuDisplayMode.expanded,
    );
    await settings.putAll({
      SettingBoxKey.interactiveDanmakuDisplayMode:
          InteractiveDanmakuDisplayMode.fullscreenOnly.index,
    });
    expect(
      Pref.interactiveDanmakuDisplayMode,
      InteractiveDanmakuDisplayMode.fullscreenOnly,
    );
  });

  testWidgets('default behavior is saved only when confirmed', (tester) async {
    final setting =
        dmSettings.singleWhere((item) => item.title == '视频互动卡片') as NormalModel;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () => setting.onTap!(context, () {}),
              child: const Text('设置'),
            );
          },
        ),
      ),
    );

    for (final action in ['取消', '确定']) {
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      final rows = find.byType(CheckboxListTile);
      final behavior = find.byType(
        PopupListTile<InteractiveDanmakuDisplayMode>,
      );
      expect(
        tester.getTopLeft(behavior).dy,
        greaterThan(tester.getBottomLeft(rows.last).dy),
      );
      expect(
        find.descendant(of: behavior, matching: find.text('始终最小化')),
        findsOneWidget,
      );
      await tester.tap(find.text('默认行为'));
      await tester.pumpAndSettle();
      final modes = tester
          .widgetList<PopupMenuItem<InteractiveDanmakuDisplayMode>>(
            find.byType(PopupMenuItem<InteractiveDanmakuDisplayMode>),
          );
      expect(modes.map((item) => (item.child as Text).data), [
        '始终完整显示',
        '仅全屏时完整显示',
        '始终最小化',
      ]);
      await tester.tap(find.text('仅全屏时完整显示'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: behavior, matching: find.text('仅全屏时完整显示')),
        findsOneWidget,
      );
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        Pref.interactiveDanmakuDisplayMode,
        action == '取消'
            ? InteractiveDanmakuDisplayMode.minimized
            : InteractiveDanmakuDisplayMode.fullscreenOnly,
      );
      expect(Pref.interactiveDanmaku, 0);
    }
  });

  for (final displayMode in InteractiveDanmakuDisplayMode.values) {
    testWidgets(
      'card can be opened and minimized above segment notices (mode: $displayMode)',
      (tester) async {
        final player = _Player();
        final video = _Video();
        final transformation = TransformationController();
        addTearDown(video.rect.dispose);
        addTearDown(transformation.dispose);
        final noticesKey = GlobalKey<AnimatedListState>();
        var noticeTaps = 0;
        final cards = InteractiveDanmaku.parse([
          CommandDm(
            idstr: 'rating',
            command: '#GRADE#',
            content: '评分测试',
            progress: 1000,
          ),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 640,
                height: 360,
                child: InteractiveDanmakuOverlay(
                  detail: _Detail(),
                  player: player,
                  video: video,
                  transformation: transformation,
                  alignment: Alignment.center,
                  cards: cards,
                  selection: InteractiveDanmakuType.grade.flag,
                  hidden: false,
                  displayMode: displayMode,
                  segmentNotices: SizedBox(
                    width: 120,
                    child: AnimatedList(
                      key: noticesKey,
                      reverse: true,
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      initialItemCount: 0,
                      itemBuilder: (context, index, animation) => Align(
                        alignment: Alignment.centerLeft,
                        child: PlayerNotice(
                          text: '跳过: 片头',
                          onTap: () => noticeTaps++,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final compact = find.widgetWithText(PlayerNotice, '评分弹幕');
        final segment = find.widgetWithText(PlayerNotice, '跳过: 片头');
        final full = find.text('评分测试');
        final listState = noticesKey.currentState!;
        final minimizeByDefault =
            displayMode != InteractiveDanmakuDisplayMode.expanded;
        if (minimizeByDefault) {
          // Initially active notices also slide in from the left.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 150));
          final halfway = tester.getRect(compact);
          expect(
            compact.hitTestable(at: const Alignment(.75, 0)),
            findsOneWidget,
          );
          await tester.pumpAndSettle();
          final settled = tester.getRect(compact);
          expect(halfway.left, closeTo(settled.left - settled.width / 2, .01));
          expect(halfway.top, settled.top);
        } else {
          await tester.pumpAndSettle();
        }
        expect(full, minimizeByDefault ? findsNothing : findsOneWidget);
        player.isFullScreen.value = true;
        await tester.pumpAndSettle();
        expect(
          full,
          displayMode == InteractiveDanmakuDisplayMode.minimized
              ? findsNothing
              : findsOneWidget,
        );
        player.isFullScreen.value = false;
        await tester.pumpAndSettle();
        expect(segment, findsNothing);
        if (minimizeByDefault) expect(compact, findsOneWidget);
        listState.insertItem(0);
        await tester.pumpAndSettle();
        final segmentRect = tester.getRect(segment);
        expect(full, minimizeByDefault ? findsNothing : findsOneWidget);
        if (!minimizeByDefault) {
          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();
        }
        expect(full, findsNothing);
        expect(tester.getRect(segment), segmentRect);
        expect(
          tester.getBottomLeft(compact).dy,
          lessThanOrEqualTo(segmentRect.top),
        );
        expect(tester.getTopLeft(compact).dx, segmentRect.left);
        expect(
          find.descendant(
            of: compact,
            matching: find.byIcon(InteractiveDanmakuType.grade.icon),
          ),
          findsOneWidget,
        );
        await tester.tap(segment);
        expect(noticeTaps, 1);
        await tester.tap(compact);
        await tester.pumpAndSettle();
        expect(full, findsOneWidget);
        expect(compact, findsNothing);
        expect(noticesKey.currentState, same(listState));
        if (displayMode == InteractiveDanmakuDisplayMode.fullscreenOnly) {
          player.isFullScreen.value = true;
          await tester.pumpAndSettle();
          player.isFullScreen.value = false;
          await tester.pumpAndSettle();
          expect(full, findsOneWidget);
        }
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(compact, findsOneWidget);
        final beforeExit = tester.getRect(compact);
        player.seek(6000);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        final halfway = tester.getRect(compact);
        expect(
          halfway.left,
          closeTo(beforeExit.left - beforeExit.width / 2, .01),
        );
        expect(halfway.top, beforeExit.top);
        expect(compact.hitTestable(at: const Alignment(.75, 0)), findsNothing);
        expect(tester.getRect(segment), segmentRect);
        await tester.pumpAndSettle();
        expect(compact, findsNothing);
        expect(full, findsNothing);
        expect(tester.getRect(segment), segmentRect);
        listState.removeItem(0, (_, _) => const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(segment, findsNothing);
      },
    );
  }
}
