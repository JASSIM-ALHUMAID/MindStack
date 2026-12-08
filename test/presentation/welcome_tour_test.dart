// P4-15: the first-launch welcome tour.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mindstack/application/settings.dart';
import 'package:mindstack/presentation/screens/app_shell.dart';
import 'package:mindstack/presentation/widgets/welcome_tour.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/container.dart';
import '../support/pump.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Pumps the app shell as on a launch where the tour was [seen] or not.
Future<ProviderContainer> _launch(
  WidgetTester tester, {
  required bool seen,
  Size size = const Size(412, 915),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = makeContainer(initialPreferences: {'tourSeen': seen});
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => const AppShell())],
  );
  addTearDown(router.dispose);
  await pumpRouter(tester, container, router);
  await _settle(tester);
  return container;
}

/// Text inside the tour only (the app behind it has its own titles).
Finder _inTour(String text) =>
    find.descendant(of: find.byType(WelcomeTour), matching: find.text(text));

Future<bool?> _savedSeen(WidgetTester tester) => tester.runAsync<bool?>(
  () async => (await SharedPreferences.getInstance()).getBool('tourSeen'),
);

void main() {
  testWidgets('the first launch shows the tour; going through every step '
      'and Start studying closes it and saves it as seen', (tester) async {
    final container = await _launch(tester, seen: false);

    expect(find.byType(WelcomeTour), findsOneWidget);
    for (var i = 0; i < kTourSteps.length; i++) {
      final step = kTourSteps[i];
      expect(
        _inTour('WELCOME · ${i + 1} OF ${kTourSteps.length}'),
        findsOneWidget,
      );
      expect(_inTour(step.title), findsOneWidget);
      expect(_inTour('Skip'), findsOneWidget, reason: 'Skip on every step');
      expect(_inTour('Back'), i == 0 ? findsNothing : findsOneWidget);
      if (i < kTourSteps.length - 1) {
        await tester.tap(_inTour('Next'));
        await tester.pumpAndSettle();
      }
    }

    await tester.tap(_inTour('Start studying'));
    await _settle(tester);

    expect(find.byType(WelcomeTour), findsNothing);
    expect(container.read(settingsProvider).tourSeen, isTrue);
    expect(await _savedSeen(tester), isTrue);
  });

  testWidgets('Back returns to the previous step', (tester) async {
    await _launch(tester, seen: false);

    await tester.tap(_inTour('Next'));
    await tester.pumpAndSettle();
    expect(_inTour('Library'), findsOneWidget);

    await tester.tap(_inTour('Back'));
    await tester.pumpAndSettle();
    expect(_inTour('Inbox'), findsOneWidget);
  });

  testWidgets('Skip closes the tour from any step and saves it as seen', (
    tester,
  ) async {
    final container = await _launch(tester, seen: false);
    await tester.tap(_inTour('Next'));
    await tester.pumpAndSettle();
    await tester.tap(_inTour('Next'));
    await tester.pumpAndSettle();

    await tester.tap(_inTour('Skip'));
    await _settle(tester);

    expect(find.byType(WelcomeTour), findsNothing);
    expect(container.read(settingsProvider).tourSeen, isTrue);
    expect(await _savedSeen(tester), isTrue);
    expect(find.text('COURSES AND DECKS'), findsOneWidget);
  });

  testWidgets('later launches skip the tour', (tester) async {
    await _launch(tester, seen: true);

    expect(find.byType(WelcomeTour), findsNothing);
    expect(find.text('COURSES AND DECKS'), findsOneWidget);
  });

  testWidgets('the tour can be replayed from Library', (tester) async {
    await _launch(tester, seen: true);

    await tester.tap(find.byTooltip('Welcome tour'));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeTour), findsOneWidget);
    expect(_inTour('WELCOME · 1 OF ${kTourSteps.length}'), findsOneWidget);

    await tester.tap(_inTour('Skip'));
    await _settle(tester);
    expect(find.byType(WelcomeTour), findsNothing);
  });

  testWidgets('every step fits a small phone at double text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launch(tester, seen: false, size: const Size(320, 568));

    for (var i = 0; i < kTourSteps.length - 1; i++) {
      await tester.tap(_inTour('Next'));
      await tester.pumpAndSettle();
    }
    expect(_inTour('Start studying'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
