import 'dart:typed_data';

import 'package:PiliPlus/pages/search/view.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/settings_search/view.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    downloadPath = appSupportDirPath = '.';
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    GStorage.historyWord = await Hive.openBox(
      'historyWord',
      bytes: Uint8List(0),
    );
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
    await GStorage.setting.putAll({
      SettingBoxKey.enableHotKey: false,
      SettingBoxKey.enableSearchRcmd: false,
      SettingBoxKey.searchSuggestion: false,
    });
  });
  tearDownAll(Hive.close);

  setUp(() async {
    await GStorage.setting.put(SettingBoxKey.recordSearchHistory, true);
    await GStorage.historyWord.clear();
    await GStorage.historyWord.put('cacheList', ['主页']);
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      GetMaterialApp(
        theme: ThemeData(extensions: const [ThemeExt()]),
        home: const SettingsSearchPage(),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> search(WidgetTester t, String query) async {
    await t.enterText(find.byType(TextField), query);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    await t.pumpAndSettle();
  }

  Future<void> clear(WidgetTester t) async {
    await t.tap(find.byIcon(Icons.clear));
    await t.pumpAndSettle();
  }

  List<String> words(WidgetTester t) => t
      .widgetList<SearchText>(find.byType(SearchText))
      .map((w) => w.text)
      .toList();

  testWidgets(
    'record only activated results, preserve the query and recall it',
    (t) async {
      await open(t);
      await search(t, '无匹配关键词');
      await clear(t);
      await search(t, '弹幕开关');
      expect(find.text('弹幕开关'), findsNWidgets(2));
      await clear(t);
      expect(words(t), isEmpty);
      await search(t, '  外部浏览  ');
      await t.tap(find.text('使用外部浏览器打开链接'));
      await clear(t);
      expect(words(t), ['外部浏览']);
      await search(t, '搜索建');
      await t.tap(find.byType(Switch));
      await clear(t);
      expect(words(t), ['搜索建', '外部浏览']);
      await t.tap(find.text('外部浏览'));
      await t.pumpAndSettle();
      expect(find.text('使用外部浏览器打开链接'), findsOneWidget);
      await clear(t);
      expect(words(t), ['搜索建', '外部浏览']);
      await t.tap(find.text('外部浏览'));
      await t.pumpAndSettle();
      await t.tap(find.text('使用外部浏览器打开链接'));
      await clear(t);
      expect(words(t), ['外部浏览', '搜索建']);
      expect(GStorage.historyWord.get('cacheList'), ['主页']);
    },
  );

  testWidgets('ignore cancelled taps and pending edits after clearing', (
    t,
  ) async {
    await open(t);
    await search(t, '外部浏览');
    final gesture = await t.startGesture(t.getCenter(find.text('使用外部浏览器打开链接')));
    await gesture.moveBy(const Offset(0, 80));
    await gesture.up();
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '片头');
    await clear(t);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('番剧片头/片尾跳过类型'), findsNothing);
    expect(words(t), isEmpty);
  });

  testWidgets('popup and dialog record on open, history survives reopening', (
    t,
  ) async {
    await open(t);
    await search(t, '片头');
    await t.tap(find.text('番剧片头/片尾跳过类型'));
    await t.pumpAndSettle();
    Get.back();
    await t.pumpAndSettle();
    await search(t, '行高');
    await t.tap(find.text('弹幕行高'));
    await t.pumpAndSettle();
    Get.back();
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(words(t), ['行高', '片头']);
    await t.longPress(find.text('行高'));
    await t.pumpAndSettle();
    expect(words(t), ['片头']);
    await t.tap(find.text('清空'));
    await t.pumpAndSettle();
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(words(t), ['片头']);
    await t.tap(find.text('清空'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认'));
    await t.pumpAndSettle();
    expect(words(t), isEmpty);
    expect(GStorage.historyWord.get('cacheList'), ['主页']);
  });

  testWidgets('incognito mode skips new results and retains old words', (
    t,
  ) async {
    await open(t);
    await search(t, '外部浏览');
    await t.tap(find.text('使用外部浏览器打开链接'));
    await clear(t);
    await t.tap(find.byTooltip('记录搜索'));
    await t.pumpAndSettle();
    expect(find.byTooltip('无痕搜索'), findsOneWidget);
    await search(t, '搜索建');
    await t.tap(find.text('搜索建议'));
    await clear(t);
    expect(words(t), ['外部浏览']);
  });

  testWidgets(
    'home history stays separate and shares the recording preference',
    (t) async {
      await open(t);
      await search(t, '外部浏览');
      await t.tap(find.text('使用外部浏览器打开链接'));
      await clear(t);
      await t.tap(find.byTooltip('记录搜索'));
      await t.pumpAndSettle();
      Get.to(() => const SearchPage());
      await t.pumpAndSettle();
      expect(words(t), ['主页']);
      expect(find.byTooltip('导入/导出历史记录'), findsOneWidget);
      await t.tap(find.byTooltip('无痕搜索'));
      await t.pumpAndSettle();
      await t.longPress(find.text('主页'));
      await t.pumpAndSettle();
      expect(words(t), isEmpty);
      Get.back();
      await t.pumpAndSettle();
      expect(find.byTooltip('记录搜索'), findsOneWidget);
      expect(words(t), ['外部浏览']);
    },
  );
}
