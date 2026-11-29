import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/today_tab.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';

void main() {
  useTestDatabase();
  testWidgets('daily tiles use distinct tones', (t) async {
    await pumpPage(t, TodayTab());
    final tiles = t.widgetList<PvTile>(find.byType(PvTile)).toList();
    expect(tiles, hasLength(2));
    expect(tiles.map((x) => x.tone).toSet().length, 2);
    expect(find.text('Calories left'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
  });
  testWidgets('daily actions route to the intended tasks', (t) async {
    String? destination;
    await pumpPage(
      t,
      TodayTab(onNavigate: (id, {segment}) => destination = id),
    );
    await press(t, 'Calories left');
    expect(destination, 'food');
    destination = null;
    await press(t, 'Weight');
    expect(destination, 'progress');
    destination = null;
    await press(t, 'See all');
    expect(destination, 'progress');
  });
  testWidgets('with no plan, Build a plan opens Training', (t) async {
    await clearAllRoutines();
    String? destination;
    await pumpPage(
      t,
      TodayTab(onNavigate: (id, {segment}) => destination = id),
    );
    expect(find.text('No plan yet'), findsOneWidget);
    await press(t, 'Build a plan');
    expect(destination, 'workout');
  });
}
