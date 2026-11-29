import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/profile_setup_screen.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/profile_setup_service.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

Finder pvField(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is PvField && w.label == label),
  matching: find.byType(TextField),
);

Future<void> tapText(WidgetTester t, String label) async {
  final f = find.text(label).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t);
}

Future<void> fill(WidgetTester t, String label, String value) async {
  final f = pvField(label);
  await t.ensureVisible(f);
  await t.enterText(f, value);
  await t.pump();
}

/// Walks the three steps with the artboard values.
Future<void> fillAllSteps(WidgetTester t) async {
  await fill(t, 'What should we call you?', 'Liad');
  await fill(t, 'Age', '30');
  await tapText(t, 'Male');
  await tapText(t, 'Continue');
  expect(find.text('Step 2 of 3'), findsOneWidget);
  await fill(t, 'Height', '175');
  await fill(t, 'Weight now', '78.5');
  await tapText(t, 'Lose fat');
  await fill(t, 'Target weight', '72');
  await fill(t, 'By', '26');
  await tapText(t, 'Continue');
  expect(find.text('Step 3 of 3'), findsOneWidget);
  await tapText(t, 'Lightly active');
  for (var i = 0; i < 5; i++) {
    final more = find.bySemanticsLabel('More training days');
    await t.ensureVisible(more);
    await t.tap(more);
    await t.pump();
  }
  await settle(t);
}

void main() {
  useTestDatabase();
  final db = DatabaseService.instance;

  test('old five-step drafts land on the right new page', () {
    expect([0, 1, 2, 3, 4].map(ProfileSetupService.migrateStep), [
      0,
      1,
      1,
      2,
      2,
    ]);
  });

  test('the flow has three steps', () {
    expect(ProfileSetupService.stepCount, 3);
  });

  testWidgets('first launch shows welcome, then three steps, then targets', (
    t,
  ) async {
    await pumpPage(t, const ProfileGate(child: Text('main')));
    await settle(t);
    expect(find.text('Train smart.\nStay private.'), findsOneWidget);
    await tapText(t, 'Get started');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    await fillAllSteps(t);
    expect(find.text('Liad · 30 · male'), findsOneWidget);
    await tapText(t, 'Finish setup');
    for (var i = 0; i < 60 && find.textContaining("You're all set").evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(find.textContaining("You're all set, Liad"), findsOneWidget);
    expect(find.text('Build my training plan'), findsOneWidget);
    expect(await db.getSetting('profile_name'), 'Liad');
    expect(await db.getSetting('training_days_per_week'), '5');
    await tapText(t, 'Skip for now');
    await settle(t, maxPumps: 60);
    expect(find.text('main'), findsOneWidget);
  });

  testWidgets('nothing is written before Finish setup', (t) async {
    await pumpPage(t, ProfileSetupScreen(onCompleted: () {}));
    await tapText(t, 'Get started');
    await fillAllSteps(t);
    expect(await db.getBodyLogs(), isEmpty);
    expect((await ProfileSetupService().load()).needsSetup, isTrue);
    expect(await db.getSetting('profile_name'), isEmpty);
  });

  testWidgets('restore link stays on the welcome screen', (t) async {
    await pumpPage(t, ProfileSetupScreen(onCompleted: () {}));
    expect(find.text('I have a backup to restore'), findsOneWidget);
    await tapText(t, 'I have a backup to restore');
    expect(find.text('Choose backup'), findsOneWidget);
  });

  testWidgets('a name longer than 30 characters is refused on step 1', (
    t,
  ) async {
    await pumpPage(t, ProfileSetupScreen(onCompleted: () {}));
    await tapText(t, 'Get started');
    await fill(t, 'What should we call you?', 'x' * 31);
    await fill(t, 'Age', '30');
    await tapText(t, 'Male');
    await tapText(t, 'Continue');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.textContaining('30 characters'), findsOneWidget);
  });

  testWidgets('editing shows the steps without welcome or targets', (t) async {
    await ProfileSetupService().complete(
      ProfileSetupDraft(
        values: const {
          'name': 'Liad',
          'age': '30',
          'sex': 'male',
          'weight': '80',
          'height_cm': '175',
          'target_weight': '75',
          'weeks': '12',
          'activity': 'moderate',
          'days': '4',
          'weight_unit': 'kg',
          'height_unit': 'cm',
        },
      ),
    );
    var done = false;
    await pumpPage(
      t,
      ProfileSetupScreen(editing: true, onCompleted: () => done = true),
    );
    expect(find.text('Train smart.\nStay private.'), findsNothing);
    expect(find.text('Save changes'), findsOneWidget);
    await tapText(t, 'Save changes');
    await settle(t, maxPumps: 60);
    expect(done, isTrue);
    expect(find.textContaining("You're all set"), findsNothing);
  });

  for (var step = 0; step < 3; step++) {
    testWidgets('step ${step + 1} fits 360dp at 1.5x with the keyboard open', (
      t,
    ) async {
      final service = ProfileSetupService();
      final state = await service.load();
      await service.saveDraft(
        ProfileSetupDraft(values: const {'age': '30'}, step: step),
        baseline: state.baseline,
      );
      await t.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: lockoutTestTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              viewInsets: const EdgeInsets.only(bottom: 300),
            ),
            child: child!,
          ),
          home: ProfileSetupScreen(onCompleted: () {}),
        ),
      );
      await t.pumpAndSettle();
      if (step == 0) {
        await t.tap(find.text('Get started'));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      final footer = find.text(step == 2 ? 'Finish setup' : 'Continue');
      expect(footer, findsOneWidget);
      expect(t.getBottomRight(footer).dy, lessThanOrEqualTo(500));
    });
  }
}
