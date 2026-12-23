import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('smoothly scrolls an inner list in a nested scroll view', (
    tester,
  ) async {
    final nestedKey = GlobalKey<NestedScrollViewState>();

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const CustomScrollBehavior(),
        home: DefaultTabController(
          length: 3,
          initialIndex: 1,
          child: NestedScrollView(
            key: nestedKey,
            scrollBehavior: const NoOverscrollIndicator(),
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              const SliverToBoxAdapter(child: SizedBox(height: 180)),
            ],
            body: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Forward'),
                    Tab(text: 'Replies'),
                    Tab(text: 'Likes'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (var tab = 0; tab < 3; tab++)
                        CustomScrollView(
                          primary: true,
                          slivers: [
                            SliverList.builder(
                              itemCount: 60,
                              itemBuilder: (context, index) => SizedBox(
                                height: 80,
                                child: Text('$tab: $index'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final outerPosition = nestedKey.currentState!.outerController.position;
    final before = outerPosition.pixels;
    final target = tester.getCenter(find.text('1: 0'));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.addPointer(location: target));
    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 100),
        timeStamp: const Duration(seconds: 1),
      ),
    );

    expect(outerPosition.pixels, closeTo(before, 0.01));

    await tester.pump();
    final activeActivity = outerPosition.activity;
    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 20),
        timeStamp: const Duration(seconds: 1, milliseconds: 16),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    expect(outerPosition.pixels, greaterThan(before));
    expect(outerPosition.activity, same(activeActivity));

    await tester.pump(const Duration(milliseconds: 120));
    expect(outerPosition.pixels, closeTo(before + 120, 1));

    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 300),
        timeStamp: const Duration(seconds: 1, milliseconds: 136),
      ),
    );
    await tester.pump();
    final crossingActivity = outerPosition.activity;
    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 20),
        timeStamp: const Duration(seconds: 1, milliseconds: 152),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    expect(outerPosition.activity, same(crossingActivity));
    await tester.pump(const Duration(milliseconds: 160));

    final innerPosition = nestedKey.currentState!.innerController.position;
    expect(outerPosition.pixels, closeTo(outerPosition.maxScrollExtent, 1));
    expect(innerPosition.pixels, greaterThan(innerPosition.minScrollExtent));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('smoothly scrolls the pointer target with a shared controller', (
    tester,
  ) async {
    final controller = ScrollController();
    const leftKey = ValueKey('left-list');
    const rightKey = ValueKey('right-list');

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const CustomScrollBehavior(),
        home: PrimaryScrollController(
          controller: controller,
          child: Row(
            children: [
              Expanded(
                child: CustomScrollView(
                  key: leftKey,
                  primary: true,
                  slivers: [
                    SliverList.builder(
                      itemCount: 60,
                      itemBuilder: (context, index) =>
                          SizedBox(height: 80, child: Text('left $index')),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  key: rightKey,
                  primary: true,
                  slivers: [
                    SliverList.builder(
                      itemCount: 60,
                      itemBuilder: (context, index) =>
                          SizedBox(height: 80, child: Text('right $index')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.positions.length, 2);
    final rightScrollable = find.descendant(
      of: find.byKey(rightKey),
      matching: find.byType(Scrollable),
    );
    final position = tester
        .state<ScrollableState>(rightScrollable.first)
        .position;
    final before = position.pixels;
    final target = tester.getCenter(find.byKey(rightKey));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.addPointer(location: target));
    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 100),
        timeStamp: const Duration(seconds: 1),
      ),
    );

    expect(position.pixels, closeTo(before, 0.01));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(position.pixels, greaterThan(before));

    await tester.pump(const Duration(milliseconds: 100));
    expect(position.pixels, closeTo(before + 100, 1));
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('keeps high-frequency wheel motion steady as input stops', (
    tester,
  ) async {
    final controller = ScrollController();
    var scrollStartCount = 0;
    var scrollEndCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const CustomScrollBehavior(),
        home: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is ScrollStartNotification) scrollStartCount++;
            if (notification is ScrollEndNotification) scrollEndCount++;
            return false;
          },
          child: CustomScrollView(
            controller: controller,
            slivers: [
              SliverList.builder(
                itemCount: 100,
                itemBuilder: (context, index) =>
                    SizedBox(height: 80, child: Text('item $index')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final position = controller.position;
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      pointer.addPointer(location: tester.getCenter(find.text('item 0'))),
    );

    final frameDeltas = <double>[];
    var timeStamp = const Duration(seconds: 1);
    var previousOffset = position.pixels;
    Object? activeActivity;
    for (var frame = 0; frame < 20; frame++) {
      for (var event = 0; event < 4; event++) {
        timeStamp += const Duration(milliseconds: 2);
        await tester.sendEventToBinding(
          pointer.scroll(const Offset(0, 10), timeStamp: timeStamp),
        );
      }
      await tester.pump(const Duration(milliseconds: 16));
      if (frame == 0) {
        activeActivity = position.activity;
      } else {
        expect(position.activity, same(activeActivity));
      }
      frameDeltas.add(position.pixels - previousOffset);
      previousOffset = position.pixels;
    }

    expect(position.pixels, greaterThan(600));

    final recentAverage =
        frameDeltas
            .skip(frameDeltas.length - 3)
            .reduce((total, delta) => total + delta) /
        3;
    await tester.pump(const Duration(milliseconds: 16));
    final settlingDelta = position.pixels - previousOffset;

    expect(recentAverage, greaterThan(0));
    expect(settlingDelta, greaterThan(recentAverage * 0.75));
    expect(settlingDelta, lessThan(recentAverage * 1.25));
    expect(scrollStartCount, 1);
    expect(scrollEndCount, 0);

    await tester.pump(const Duration(milliseconds: 120));
    expect(scrollEndCount, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('leaves trackpad pointer scrolling on the framework path', (
    tester,
  ) async {
    final controller = ScrollController();

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const CustomScrollBehavior(),
        home: CustomScrollView(
          controller: controller,
          slivers: [
            SliverList.builder(
              itemCount: 60,
              itemBuilder: (context, index) =>
                  SizedBox(height: 80, child: Text('item $index')),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final before = controller.position.pixels;
    final pointer = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(
      pointer.addPointer(location: tester.getCenter(find.text('item 0'))),
    );
    await tester.sendEventToBinding(
      pointer.scroll(
        const Offset(0, 100),
        timeStamp: const Duration(seconds: 1),
      ),
    );

    expect(controller.position.pixels, closeTo(before + 100, 0.01));

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
