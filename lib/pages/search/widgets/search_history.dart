import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/disabled_icon.dart';
import 'package:PiliPlus/common/widgets/sliver_wrap.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class SearchHistorySliver extends StatelessWidget {
  const SearchHistorySliver({
    super.key,
    required this.words,
    required this.onTap,
    required this.onRemove,
    required this.onClear,
    this.topPadding = 6,
    this.exportButton,
  });

  final List<String> words;
  final ValueChanged<String> onTap;
  final ValueChanged<String> onRemove;
  final VoidCallback onClear;
  final double topPadding;
  final Widget? exportButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.secondary;
    return SliverPadding(
      padding: .fromLTRB(10, topPadding, 6, 25),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverPadding(
            padding: const .fromLTRB(6, 0, 6, 6),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text(
                    '搜索历史',
                    strutStyle: const StrutStyle(leading: 0, height: 1),
                    style: theme.textTheme.titleMedium!.copyWith(
                      height: 1,
                      fontWeight: theme.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _recordButton(theme),
                  ?exportButton,
                  const Spacer(),
                  TextButton.icon(
                    style: const ButtonStyle(
                      visualDensity: .compact,
                      tapTargetSize: .shrinkWrap,
                      padding: WidgetStatePropertyAll(
                        .symmetric(horizontal: 10),
                      ),
                    ),
                    onPressed: () => showConfirmDialog(
                      context: context,
                      title: const Text('确定清空搜索历史？'),
                      onConfirm: onClear,
                    ),
                    icon: Icon(
                      Icons.clear_all_outlined,
                      size: 18,
                      color: secondary,
                    ),
                    label: Text(
                      '清空',
                      style: TextStyle(height: 1, color: secondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverFixedWrap(
            mainAxisExtent: 16 + MediaQuery.textScalerOf(context).scale(14),
            spacing: 8,
            runSpacing: 8,
            delegate: SliverChildBuilderDelegate(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
              childCount: words.length,
              (context, index) => SearchText(
                text: words[index],
                onTap: onTap,
                onLongPress: onRemove,
                height: 1,
                maxLines: 1,
                fontSize: 14,
                overflow: .ellipsis,
                padding: const .fromLTRB(11, 8, 11, 0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recordButton(ThemeData theme) => StreamBuilder(
    stream: GStorage.setting.watch(key: SettingBoxKey.recordSearchHistory),
    builder: (context, _) {
      final enable = Pref.recordSearchHistory;
      return IconButton(
        iconSize: 22,
        tooltip: enable ? '记录搜索' : '无痕搜索',
        icon: DisabledIcon(
          disable: !enable,
          child: Icon(
            Icons.history,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
          ),
        ),
        style: const ButtonStyle(
          visualDensity: .comfortable,
          tapTargetSize: .shrinkWrap,
          padding: WidgetStatePropertyAll(.zero),
        ),
        onPressed: () => GStorage.setting.put(
          SettingBoxKey.recordSearchHistory,
          !enable,
        ),
      );
    },
  );
}
