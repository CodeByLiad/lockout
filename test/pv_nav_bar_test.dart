import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/house/nv_app_navigation.dart';
import 'package:lockout/widgets/pv/pv_nav_bar.dart';

void main() {
  Widget host(int index, ValueChanged<int> onTap, {bool food = true}) => MaterialApp(
      theme: LockoutTheme.build(Brightness.light),
      home: Scaffold(body: Stack(children: [Align(alignment: Alignment.bottomCenter,
          child: PvNavBar(tabs: NvAppNavigation.visibleTabs(foodTabEnabled: food),
              currentIndex: index, onTap: onTap))])));

  testWidgets('only the active tab shows its label text', (t) async {
    await t.pumpWidget(host(0, (_) {}));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Training'), findsNothing);
    expect(find.bySemanticsLabel('Training'), findsOneWidget);
  });

  testWidgets('tapping an inactive tab reports its index', (t) async {
    int? tapped;
    await t.pumpWidget(host(0, (i) => tapped = i));
    await t.tap(find.bySemanticsLabel('Progress'));
    expect(tapped, 2);
  });

  testWidgets('food tab disappears when disabled', (t) async {
    await t.pumpWidget(host(0, (_) {}, food: false));
    expect(find.bySemanticsLabel('Food'), findsNothing);
  });

  testWidgets('fits 360dp at 1.5x text without overflow', (t) async {
    t.view.physicalSize = const Size(360 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MediaQuery(data: const MediaQueryData(
        size: Size(360, 800), textScaler: TextScaler.linear(1.5)), child: host(1, (_) {})));
    expect(t.takeException(), isNull);
  });
}
