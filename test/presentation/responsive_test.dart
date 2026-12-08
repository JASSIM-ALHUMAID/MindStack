// P4-12: every main screen at the target sizes, in both orientations, at
// normal and double text size. A layout overflow anywhere fails the test,
// because Flutter reports it as an error. Each screen is scrolled to the end
// so lazily built rows are laid out too.
//
// The sizes and the per-screen checklist are in docs/phase4/accessibility.md.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/tab.dart';
import 'package:mindstack/data/seed.dart';
import 'package:mindstack/presentation/screens/app_shell.dart';
import 'package:mindstack/presentation/screens/deck_editor_screen.dart';

import '../support/container.dart';
import '../support/pump.dart';

/// Logical sizes in portrait. Landscape swaps width and height.
const Map<String, Size> kTargetSizes = {
  'small phone': Size(320, 568), // iPhone SE (1st gen), small Android
  'large phone': Size(412, 915), // Pixel 7 class
  'tablet': Size(800, 1280), // 10-inch Android tablet
};

const List<double> kTextScales = [1.0, 2.0];

/// Lets the in-memory database and its streams settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Pumps the app shell (opening on Library) with the sample data.
Future<GoRouter> pumpApp(WidgetTester tester, Size size, double scale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final container = _container = makeContainer();
  // AppShell does not run the startup gate, so seed the sample library here.
  await tester.runAsync(() async {
    await seedIfNeeded(
      container.read(databaseProvider),
      container.read(seedDataProvider),
    );
  });
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const AppShell()),
      GoRoute(
        path: '/deck/:deckId',
        builder: (_, state) =>
            DeckEditorScreen(deckId: state.pathParameters['deckId']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpRouter(tester, container, router);
  await _settle(tester);
  return router;
}

/// The container of the app pumped by [pumpApp].
late ProviderContainer _container;

const _tabs = ['INBOX', 'LIBRARY', 'REVIEW', 'QUIZ', 'STATS'];

/// Opens the bottom navigation tab with [label].
Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await _settle(tester);
  expect(
    _container.read(tabIndexProvider),
    _tabs.indexOf(label),
    reason: 'tapping $label did not open that tab',
  );
}

/// Opens the Deck Editor of the sample deck "Flutter Widgets" from Library.
///
/// It is pushed through the router, as tapping the deck row does: these
/// tests check layout, and Library's own navigation is covered by
/// shared_state_flow_test.
Future<void> openSampleDeck(WidgetTester tester, GoRouter router) async {
  await openTab(tester, 'LIBRARY');
  expect(
    find.text("Couldn't load this. Please try again."),
    findsNothing,
    reason: 'Library failed to load',
  );
  unawaited(router.push('/deck/d1'));
  await _settle(tester);
  expect(router.state.uri.toString(), '/deck/d1');
  expect(find.text('Flutter Widgets'), findsWidgets);
}

/// The vertical list of the screen on top.
Finder get _screenList => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .hitTestable();

/// Scrolls the visible screen from top to bottom, a screenful at a time.
Future<void> scrollThrough(WidgetTester tester) async {
  if (_screenList.evaluate().isEmpty) return;
  final state = tester.state<ScrollableState>(_screenList.first);
  final position = state.position;
  for (var i = 0; i < 40 && position.pixels < position.maxScrollExtent; i++) {
    position.jumpTo(
      math.min(
        position.pixels + position.viewportDimension * 0.8,
        position.maxScrollExtent,
      ),
    );
    await tester.pump();
  }
  position.jumpTo(0);
  await tester.pump();
}

/// Visits Inbox, Library, Deck Editor, Review (with the answer and ratings
/// shown), Quiz and Stats.
Future<void> visitEveryScreen(WidgetTester tester, GoRouter router) async {
  await openTab(tester, 'INBOX');
  await scrollThrough(tester);

  await openTab(tester, 'LIBRARY');
  await scrollThrough(tester);

  await openSampleDeck(tester, router);
  await scrollThrough(tester);
  await tester.tap(find.byTooltip('Back to Library'));
  await _settle(tester);

  await openTab(tester, 'REVIEW');
  final reveal = find.text('TAP TO REVEAL ANSWER');
  if (reveal.evaluate().isNotEmpty) {
    await tester.ensureVisible(reveal);
    await tester.pumpAndSettle();
    await tester.tap(reveal);
    await _settle(tester);
    expect(find.text('RATE RECALL ACCURACY'), findsOneWidget);
  }
  await scrollThrough(tester);

  await openTab(tester, 'QUIZ');
  await scrollThrough(tester);

  await openTab(tester, 'STATS');
  await scrollThrough(tester);
}

void main() {
  for (final MapEntry(key: name, value: portrait) in kTargetSizes.entries) {
    for (final landscape in [false, true]) {
      final size = landscape ? portrait.flipped : portrait;
      final orientation = landscape ? 'landscape' : 'portrait';
      for (final scale in kTextScales) {
        testWidgets('$name $orientation at ${scale}x text: every main screen '
            'lays out without overflow', (tester) async {
          final router = await pumpApp(tester, size, scale);
          await visitEveryScreen(tester, router);
        });
      }
    }
  }

  testWidgets('the screen header puts its actions under the title at large '
      'text', (tester) async {
    await pumpApp(tester, kTargetSizes['small phone']!, 2.0);

    final title = tester.getRect(find.text('Library'));
    final action = tester.getRect(find.text('Course'));
    expect(action.top, greaterThanOrEqualTo(title.bottom));
  });

  testWidgets('the bottom navigation labels stop growing by 1.5x text', (
    tester,
  ) async {
    await pumpApp(tester, kTargetSizes['large phone']!, 2.0);

    // Material's NavigationBar caps its labels (at 1.3x in Flutter 3.47), so
    // they fit its fixed height; the rest of the app follows the full 2x.
    final label = tester.element(find.text('INBOX').last);
    expect(MediaQuery.textScalerOf(label).scale(10), lessThanOrEqualTo(15));
    final title = tester.element(find.text('Library'));
    expect(MediaQuery.textScalerOf(title).scale(10), 20);
  });

  group('tap targets on every main screen', () {
    for (final scale in kTextScales) {
      testWidgets('at ${scale}x text are at least 48 dp and labelled', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final router = await pumpApp(
          tester,
          kTargetSizes['large phone']!,
          scale,
        );

        Future<void> check(String screen) async {
          await expectLater(
            tester,
            meetsGuideline(androidTapTargetGuideline),
            reason: '$screen: tap target under 48 dp',
          );
          await expectLater(
            tester,
            meetsGuideline(labeledTapTargetGuideline),
            reason: '$screen: tappable without a label',
          );
        }

        for (final tab in _tabs) {
          await openTab(tester, tab);
          await check(tab);
        }
        final reveal = find.text('TAP TO REVEAL ANSWER');
        await openTab(tester, 'REVIEW');
        if (reveal.evaluate().isNotEmpty) {
          await tester.ensureVisible(reveal);
          await tester.pumpAndSettle();
          await tester.tap(reveal);
          await _settle(tester);
          await check('Review ratings');
        }
        await openSampleDeck(tester, router);
        await check('Deck Editor');

        semantics.dispose();
      });
    }
  });
}
