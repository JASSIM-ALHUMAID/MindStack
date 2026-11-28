import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mindstack/application/inbox.dart';
import 'package:mindstack/application/library.dart';
import 'package:mindstack/application/stats.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/models/draft_card.dart';
import 'package:mindstack/presentation/screens/app_shell.dart';
import 'package:mindstack/presentation/screens/deck_editor_screen.dart';

import '../support/container.dart';
import '../support/pump.dart';

/// Four drafts as OCR leaves them after a camera photo of a slide.
const _drafts = [
  ('What is osmosis?', 'Water moving across a membrane'),
  ('What is diffusion?', 'Particles spreading out'),
  ('What is a cell?', 'The basic unit of life'),
  ('What is ATP?', 'The cell energy carrier'),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await _settle(tester);
}

void main() {
  testWidgets('demo chain: Save selected in the Inbox updates Library, Deck '
      'Editor, Review, Quiz and, after a rating, Stats', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // An empty database: no sample data, so every count below is exact.
    final container = makeContainer();
    late String deckId;
    await tester.runAsync(() async {
      final library = container.read(libraryCommandsProvider);
      final course = await library.createCourse(
        title: 'Biology 101',
        examDate: DateTime(2026, 12, 20),
      );
      deckId = await library.createDeck(courseId: course, title: 'Biology');
      await container.read(inboxCommandsProvider).addDrafts([
        for (final (i, (q, a)) in _drafts.indexed)
          DraftCard(
            id: 'draft-$i',
            source: CardSource.photo,
            sourceRef: 'Photo 1',
            question: q,
            answer: a,
          ),
      ]);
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

    // Before: Library shows the deck empty; Quiz has too few cards.
    expect(find.text('0 CARDS'), findsOneWidget);
    await _openTab(tester, 'QUIZ');
    expect(find.text('Add at least 4 cards to start a quiz'), findsOneWidget);

    // THE ACTION: Inbox → Save selected (4) → Biology.
    await _openTab(tester, 'INBOX');
    await tester.tap(find.text('Save selected (4) to a deck'));
    await _settle(tester);
    await tester.tap(find.text('Biology').last);
    await _settle(tester);
    expect(find.text('4 cards saved to Biology'), findsOneWidget);
    expect(find.text('No drafts yet. Import something above.'), findsOneWidget);

    // Library: the deck row now counts the cards.
    await _openTab(tester, 'LIBRARY');
    expect(find.text('4 CARDS'), findsOneWidget);

    // Deck Editor: all four cards are listed.
    await tester.tap(find.text('Biology'));
    await _settle(tester);
    expect(router.state.uri.toString(), '/deck/$deckId');
    for (final (question, _) in _drafts) {
      expect(find.text(question), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Back to Library'));
    await _settle(tester);

    // Quiz: four cards are enough, so the quiz is built from them.
    await _openTab(tester, 'QUIZ');
    expect(find.text('QUESTION 1 OF 4'), findsOneWidget);

    // Review: the four new cards are due; rate the first one Again.
    await _openTab(tester, 'REVIEW');
    final shown = _drafts.firstWhere(
      (d) => find.text(d.$1).evaluate().isNotEmpty,
    );
    await tester.tap(find.text(shown.$1));
    await _settle(tester);
    expect(find.text(shown.$2), findsOneWidget);
    await tester.tap(find.text('Again'));
    await _settle(tester);

    // Stats: the rating shows up as a one-day streak and a weak card.
    await _openTab(tester, 'STATS');
    expect(find.text('BEST: 1 DAY'), findsOneWidget);
    expect(find.text(' DAY'), findsOneWidget);
    expect(find.text(shown.$1), findsOneWidget);
    expect(
      container.read(weakestCardsProvider).requireValue.single.question,
      shown.$1,
    );
  });
}
