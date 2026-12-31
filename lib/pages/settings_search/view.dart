import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/pages/search/controller.dart' show DebounceStreamState;
import 'package:PiliPlus/pages/search/widgets/search_history.dart';
import 'package:PiliPlus/pages/setting/models/dm_settings.dart';
import 'package:PiliPlus/pages/setting/models/dyn_settings.dart';
import 'package:PiliPlus/pages/setting/models/extra_settings.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/models/play_settings.dart';
import 'package:PiliPlus/pages/setting/models/privacy_settings.dart';
import 'package:PiliPlus/pages/setting/models/recommend_settings.dart';
import 'package:PiliPlus/pages/setting/models/reply_settings.dart';
import 'package:PiliPlus/pages/setting/models/style_settings.dart';
import 'package:PiliPlus/pages/setting/models/video_settings.dart';
import 'package:PiliPlus/pages/setting/widgets/setting_activated.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/waterfall.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSearchPage extends StatefulWidget {
  const SettingsSearchPage({super.key});

  @override
  State<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState
    extends DebounceStreamState<SettingsSearchPage, String> {
  final _textEditingController = TextEditingController();
  static const _historyKey = 'settingsSearchHistory';
  String _query = '';
  List<SettingsModel> _results = const [];
  late final _settings = [
    ...extraSettings,
    ...dmSettings,
    ...replySettings,
    ...dynSettings,
    ...privacySettings,
    ...recommendSettings,
    ...videoSettings,
    ...playSettings,
    ...styleSettings,
  ];

  void _onChanged(String value) {
    if (value.trim().isEmpty) {
      onValueChanged('');
    } else {
      ctr!.add(value);
    }
  }

  @override
  void onValueChanged(String value) {
    final query = value.trim();
    // An earlier debounced edit may arrive after clearing or recalling a word.
    if (query != _textEditingController.text.trim() || query == _query) return;
    final term = query.toLowerCase();
    setState(() {
      _query = query;
      _results = term.isEmpty
          ? const []
          : _settings
                .where(
                  (item) =>
                      item.effectiveTitle.toLowerCase().contains(term) ||
                      item.effectiveSubtitle?.toLowerCase().contains(term) ==
                          true,
                )
                .toList();
    });
  }

  void _search(String word) {
    _textEditingController.value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
    );
    onValueChanged(word);
  }

  List<String> get _history => List<String>.from(
    GStorage.historyWord.get(_historyKey) ?? const <String>[],
  );

  bool _onActivated(SettingActivated notification) {
    if (Pref.recordSearchHistory &&
        _query.isNotEmpty &&
        _query == _textEditingController.text.trim()) {
      final words = _history;
      if (words.firstOrNull != _query) {
        final term = _query.toLowerCase();
        words
          ..removeWhere((word) => word.toLowerCase() == term)
          ..insert(0, _query);
        GStorage.historyWord.put(_historyKey, words);
      }
    }
    return true;
  }

  void _deleteHistory([String? word]) {
    if (word == null) {
      GStorage.historyWord.delete(_historyKey);
    } else {
      GStorage.historyWord.put(_historyKey, _history..remove(word));
    }
    if (mounted) setState(() {});
  }

  Widget _buildContent() {
    if (_query.isEmpty) {
      final words = _history;
      if (words.isEmpty) return const SliverToBoxAdapter();
      return SearchHistorySliver(
        words: words,
        onTap: _search,
        onRemove: _deleteHistory,
        onClear: _deleteHistory,
      );
    }
    if (_results.isEmpty) return const HttpError();
    return NotificationListener<SettingActivated>(
      onNotification: _onActivated,
      child: SliverMasonryGrid(
        gridDelegate: gridDelegate,
        delegate: SliverChildBuilderDelegate(
          (context, index) => _results[index].widget,
          childCount: _results.length,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _textEditingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            onPressed: () {
              if (_textEditingController.text.isNotEmpty) {
                _search('');
              } else {
                Get.back();
              }
            },
            icon: const Icon(Icons.clear),
          ),
          const SizedBox(width: 10),
        ],
        title: TextField(
          autofocus: true,
          controller: _textEditingController,
          textAlignVertical: TextAlignVertical.center,
          onChanged: _onChanged,
          decoration: const InputDecoration(
            isDense: true,
            hintText: '搜索',
            visualDensity: .standard,
            border: InputBorder.none,
          ),
        ),
      ),
      body: ViewInsetsSafeArea(
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea.all(sliver: _buildContent()),
          ],
        ),
      ),
    );
  }

  late final gridDelegate = SliverSimpleGridDelegateWithMaxCrossAxisExtent_(
    maxCrossAxisExtent: Grid.smallCardWidth * 2,
  );
}
