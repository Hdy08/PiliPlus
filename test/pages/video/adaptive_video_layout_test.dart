import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _player = ValueKey('player');
const _body = ValueKey('body');

Future<void> _layout(
  WidgetTester tester,
  VideoLayoutType type, {
  AdaptivePlayerSize? adaptive,
  bool fullscreen = false,
  EdgeInsets padding = EdgeInsets.zero,
}) => tester.pumpWidget(
  Center(
    child: SizedBox.square(
      dimension: 600,
      child: VideoLayout(
        layoutType: type,
        adaptive: adaptive,
        padding: padding,
        isFullScreen: fullscreen,
        isPortrait: false,
        appBar: const SizedBox(),
        player: const SizedBox(key: _player),
        body: const SizedBox(key: _body),
        intro: null,
      ),
    ),
  ),
);

void main() {
  testWidgets('square window respects vertical width limit and aspect ratio', (
    tester,
  ) async {
    await _layout(tester, .SV, adaptive: (ratio: 0.75, limit: 0.5));
    expect(tester.getSize(find.byKey(_player)), const Size(300, 600));
    expect(tester.getSize(find.byKey(_body)), const Size(300, 600));
    await _layout(tester, .SV, adaptive: (ratio: 0.4, limit: 0.5));
    expect(tester.getSize(find.byKey(_player)), const Size(240, 600));
    expect(
      tester.getTopLeft(find.byKey(_body)),
      tester.getTopRight(find.byKey(_player)),
    );
  });

  testWidgets('horizontal height responds to limits, aspect and default mode', (
    tester,
  ) async {
    await _layout(tester, .HS, adaptive: (ratio: 1.2, limit: 0.5));
    expect(tester.getSize(find.byKey(_player)), const Size(600, 300));
    expect(tester.getSize(find.byKey(_body)), const Size(600, 300));
    await _layout(tester, .HS, adaptive: (ratio: 3.0, limit: 0.5));
    expect(tester.getSize(find.byKey(_player)), const Size(600, 200));
    await _layout(tester, .HS);
    expect(tester.getSize(find.byKey(_player)), const Size(600, 240));
  });

  testWidgets('safe area reduces limits and fullscreen uses the whole window', (
    tester,
  ) async {
    const insets = EdgeInsets.fromLTRB(10, 20, 30, 40);
    for (final type in [VideoLayoutType.SV, VideoLayoutType.HS]) {
      final adaptive = (ratio: type == .SV ? 0.8 : 1.25, limit: 0.5);
      await _layout(tester, type, adaptive: adaptive, padding: insets);
      expect(
        tester.getSize(find.byKey(_player)),
        type == .SV ? const Size(280, 540) : const Size(600, 270),
      );
      await _layout(
        tester,
        type,
        adaptive: adaptive,
        padding: insets,
        fullscreen: true,
      );
      expect(tester.getSize(find.byKey(_player)), const Size.square(600));
    }
  });
}
