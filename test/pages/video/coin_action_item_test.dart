import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final selected in [false, true]) {
    testWidgets(
      'coin keeps its size inside the triple ring (selected=$selected)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Row(
              children: [
                ActionItem(
                  icon: const Icon(Icons.paid_outlined),
                  selectIcon: const Icon(Icons.paid),
                  iconAsset: Assets.coin0,
                  selectIconAsset: Assets.coin1,
                  selectStatus: selected,
                  animation: const AlwaysStoppedAnimation(0.5),
                ),
              ],
            ),
          ),
        );
        final ring = find.byType(TripleWidget);
        final coin = find.byType(SvgPicture);
        expect(tester.getSize(ring), const Size.square(28));
        expect(tester.getSize(coin), const Size.square(18));
        expect(tester.getCenter(coin), tester.getCenter(ring));
      },
    );
  }

  testWidgets('overlay coin respects icon size and keeps the full tap area', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ActionItem(
            expand: false,
            hitSize: const Size(45, 36),
            iconSize: 20,
            icon: const Icon(Icons.paid_outlined),
            iconAsset: Assets.coin0,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );
    final button = find.byType(ActionItem);
    final coin = find.byType(SvgPicture);
    expect(tester.getSize(button), const Size(45, 36));
    expect(tester.getSize(coin), const Size.square(20));
    expect(tester.getCenter(coin), tester.getCenter(button));
    await tester.tapAt(tester.getTopLeft(button) + const Offset(4, 4));
    expect(tapped, isTrue);
  });
}
