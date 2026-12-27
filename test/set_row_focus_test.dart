import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/pv/pv.dart';

void main() {
  testWidgets('focusing the kg field selects its value so typing replaces it',
      (t) async {
    final seen = <String>[];
    await t.pumpWidget(MaterialApp(
      theme: LockoutTheme.build(Brightness.light),
      home: Scaffold(
        body: PvSetRow(
          index: 1,
          weight: 0,
          reps: 12,
          completed: false,
          onWeight: (w) => seen.add('$w'),
          onReps: (_) {},
          onToggle: () {},
        ),
      ),
    ));
    await t.tap(find.byType(TextField).first);
    await t.pump();
    final field = t.widget<TextField>(find.byType(TextField).first);
    final sel = field.controller!.selection;
    expect(sel.start, 0);
    expect(sel.end, field.controller!.text.length);
    expect(field.controller!.text, isNotEmpty);
  });
}
