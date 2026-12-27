import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_colors.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/pv/pv.dart';

Widget host(Widget child, {Brightness b = Brightness.light}) => MaterialApp(
    theme: LockoutTheme.build(b), home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('PvPillButton fires and exposes its label', (t) async {
    var taps = 0;
    await t.pumpWidget(host(PvPillButton(label: 'Start workout', onPressed: () => taps++)));
    await t.tap(find.text('Start workout'));
    expect(taps, 1);
    expect(find.bySemanticsLabel('Start workout'), findsOneWidget);
  });

  testWidgets('PvPillButton is at least 48dp tall', (t) async {
    await t.pumpWidget(host(PvPillButton(label: 'Go', onPressed: () {}, height: 44)));
    expect(t.getSize(find.byType(PvPillButton)).height, greaterThanOrEqualTo(48));
  });

  testWidgets('PvIconCircle requires and exposes a semantic label', (t) async {
    await t.pumpWidget(host(PvIconCircle(icon: Icons.add, semanticLabel: 'Add', onPressed: () {})));
    expect(find.bySemanticsLabel('Add'), findsOneWidget);
  });

  testWidgets('PvTile uses the tone colour from the tokens', (t) async {
    await t.pumpWidget(host(const PvTile(tone: PvTileTone.peach, child: Text('x'))));
    final box = t.widget<DecoratedBox>(find.descendant(
        of: find.byType(PvTile), matching: find.byType(DecoratedBox)).first);
    expect((box.decoration as BoxDecoration).color, LockoutColors.light.tilePeach);
  });

  testWidgets('PvStepper clamps to min and max', (t) async {
    var v = 1;
    await t.pumpWidget(host(StatefulBuilder(builder: (c, set) => PvStepper(
        value: v, min: 1, max: 2, semanticNoun: 'sets',
        onChanged: (n) => set(() => v = n)))));
    await t.tap(find.bySemanticsLabel('Fewer sets'));
    expect(v, 1);
    await t.tap(find.bySemanticsLabel('More sets'));
    await t.tap(find.bySemanticsLabel('More sets'));
    expect(v, 2);
  });

  testWidgets('PvSegmented reports the tapped option', (t) async {
    String sel = 'system';
    await t.pumpWidget(host(StatefulBuilder(builder: (c, set) => PvSegmented<String>(
        label: 'Theme', selected: sel,
        options: const [('system', 'System'), ('light', 'Light'), ('dark', 'Dark')],
        onChanged: (v) => set(() => sel = v)))));
    await t.tap(find.text('Dark'));
    await t.pump();
    expect(sel, 'dark');
  });

  testWidgets('PvSunsetGlow paints nothing (60-30-10: no decorative glow)', (t) async {
    await t.pumpWidget(host(const SizedBox(width: 200, height: 200,
        child: PvSunsetGlow(size: Size(200, 200)))));
    expect(find.descendant(of: find.byType(PvSunsetGlow),
        matching: find.byType(DecoratedBox)), findsNothing);
  });
}
