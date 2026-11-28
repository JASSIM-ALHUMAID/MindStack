import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/data/database/app_database.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/models/draft_card.dart';
import 'package:mindstack/domain/models/flashcard.dart';
import 'package:mindstack/presentation/screens/inbox_screen.dart';
import 'package:mindstack/presentation/screens/review_screen.dart';

import '../support/container.dart';
import '../support/pump.dart';

const _mcq = DraftCard(
  id: 'mcq',
  source: CardSource.pdf,
  sourceRef: 'Page 4',
  question: 'Which is a programming language?',
  answer: 'Python',
  choices: ['HTML', 'Python', 'CSS'],
  correctIndex: 1,
);

/// The Inbox with the sample library and [drafts] as its only drafts
Future<ProviderContainer> _pumpInbox(
  WidgetTester tester, {
  List<DraftCard> drafts = const [_mcq],
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = makeContainer();
  await container.read(appStartupProvider.future);
  final repo = container.read(draftRepositoryProvider);
  await repo.clear();
  await repo.insertAll(drafts);
  await pumpInApp(tester, container, const InboxScreen());
  await tester.pumpAndSettle();
  return container;
}

AppDatabase _db(ProviderContainer container) =>
    container.read(databaseProvider);

Future<List<FlashcardRow>> _cardsIn(ProviderContainer c, String deck) async {
  final db = _db(c);
  final decks = await (db.select(
    db.decks,
  )..where((d) => d.title.equals(deck))).get();
  if (decks.isEmpty) return const [];
  return (db.select(
    db.flashcards,
  )..where((f) => f.deckId.equals(decks.single.id))).get();
}

void main() {
  group('multiple-choice drafts', () {
    testWidgets('the tile lists the choices and ticks the right one', (
      tester,
    ) async {
      await _pumpInbox(tester);

      expect(find.text('Which is a programming language?'), findsOneWidget);
      for (final label in ['A.', 'B.', 'C.']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('HTML'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Correct answer')), findsOneWidget);
    });

    testWidgets('EDIT changes a choice and the mark', (tester) async {
      final container = await _pumpInbox(tester);

      await tester.tap(find.text('EDIT'));
      await tester.pumpAndSettle();
      expect(find.text('Multiple choice'.toUpperCase()), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'CSS'), 'Java');
      await tester.tap(find.bySemanticsLabel('Mark choice C as correct'));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      final draft = (await _db(
        container,
      ).select(_db(container).draftCards).get()).single;
      expect(draft.choices, ['HTML', 'Python', 'Java']);
      expect(draft.correctIndex, 2);
      expect(draft.answer, 'Java');
    });

    testWidgets('removing the marked choice asks for a new mark', (
      tester,
    ) async {
      await _pumpInbox(tester);
      await tester.tap(find.text('EDIT'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Remove choice B'));
      await tester.pump();

      expect(find.text('Mark the right choice'), findsOneWidget);
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save changes'),
      );
      expect(save.onPressed, isNull);
      // Two choices left: neither can be removed
      expect(find.byTooltip('Remove choice A'), findsNothing);
    });

    testWidgets('Add choice stops at four', (tester) async {
      await _pumpInbox(tester);
      await tester.tap(find.text('EDIT'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add choice'));
      await tester.pump();

      expect(find.widgetWithText(TextFormField, 'Choice D'), findsOneWidget);
      expect(find.text('Add choice'), findsNothing);
    });

    testWidgets('a blank choice is not saved', (tester) async {
      final container = await _pumpInbox(tester);
      await tester.tap(find.text('EDIT'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'HTML'), ' ');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.text('Enter choice A'), findsOneWidget);
      final draft = (await _db(
        container,
      ).select(_db(container).draftCards).get()).single;
      expect(draft.choices, ['HTML', 'Python', 'CSS']);
    });
  });

  group('deck chooser', () {
    Future<ProviderContainer> openChooser(WidgetTester tester) async {
      final container = await _pumpInbox(tester);
      await tester.tap(find.text('Save selected (1) to a deck'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('lists every deck under All courses', (tester) async {
      await openChooser(tester);

      expect(find.text('All courses'), findsOneWidget);
      for (final deck in [
        'Flutter Widgets',
        'Dart fundamentals',
        'Riverpod state',
        'Navigation & routing',
      ]) {
        expect(find.text(deck), findsOneWidget);
      }
      expect(find.textContaining('New deck in'), findsNothing);
    });

    testWidgets('a course chip filters the decks', (tester) async {
      await openChooser(tester);

      await tester.tap(
        find.widgetWithText(ChoiceChip, 'SWE 463 · Flutter Lab'),
      );
      await tester.pump();

      expect(find.text('Riverpod state'), findsOneWidget);
      expect(find.text('Flutter Widgets'), findsNothing);
      expect(find.text('New deck in SWE 463 · Flutter Lab'), findsOneWidget);
    });

    testWidgets('picking a deck saves the drafts with their choices', (
      tester,
    ) async {
      final container = await openChooser(tester);

      await tester.tap(find.text('Riverpod state'));
      await tester.pumpAndSettle();

      expect(find.text('1 cards saved to Riverpod state'), findsOneWidget);
      final saved = (await _cardsIn(
        container,
        'Riverpod state',
      )).where((c) => c.question == 'Which is a programming language?');
      expect(saved.single.choices, ['HTML', 'Python', 'CSS']);
      expect(saved.single.correctIndex, 1);
    });

    testWidgets('New deck creates it in the course and saves there', (
      tester,
    ) async {
      final container = await openChooser(tester);
      await tester.tap(
        find.widgetWithText(ChoiceChip, 'SWE 463 · Flutter Lab'),
      );
      await tester.pump();

      await tester.tap(find.text('New deck in SWE 463 · Flutter Lab'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Week 9 quiz');
      await tester.tap(find.text('Save Deck'));
      await tester.pumpAndSettle();

      expect(find.text('1 cards saved to Week 9 quiz'), findsOneWidget);
      expect(await _cardsIn(container, 'Week 9 quiz'), hasLength(1));
      final db = _db(container);
      final deck = await (db.select(
        db.decks,
      )..where((d) => d.title.equals('Week 9 quiz'))).getSingle();
      expect(deck.courseId, 'c2');
      expect(find.text('Which is a programming language?'), findsNothing);
    });

    testWidgets('New course then a deck in it saves there', (tester) async {
      final container = await openChooser(tester);

      await tester.tap(find.text('New course'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Course title'),
        'Biology',
      );
      await tester.tap(find.widgetWithText(TextFormField, 'Exam date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Course'));
      await tester.pumpAndSettle();

      expect(find.text('NEW DECK · BIOLOGY'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Cells');
      await tester.tap(find.text('Save Deck'));
      await tester.pumpAndSettle();

      expect(find.text('1 cards saved to Cells'), findsOneWidget);
      final db = _db(container);
      final course = await (db.select(
        db.courses,
      )..where((c) => c.title.equals('Biology'))).getSingle();
      final deck = await (db.select(
        db.decks,
      )..where((d) => d.title.equals('Cells'))).getSingle();
      expect(deck.courseId, course.id);
      expect(await _cardsIn(container, 'Cells'), hasLength(1));
    });

    testWidgets('closing the deck sheet saves nothing', (tester) async {
      final container = await openChooser(tester);
      await tester.tap(find.text('New course'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Which is a programming language?'), findsOneWidget);
      final db = _db(container);
      expect(await db.select(db.draftCards).get(), hasLength(1));
    });

    testWidgets('Cancel keeps the drafts', (tester) async {
      final container = await openChooser(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Choose deck'), findsNothing);
      final db = _db(container);
      expect(await db.select(db.draftCards).get(), hasLength(1));
    });
  });

  testWidgets('Review shows the choices and marks the right one on reveal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = makeContainer();
    await container.read(appStartupProvider.future);
    final db = container.read(databaseProvider);
    await db.delete(db.flashcards).go();
    await container
        .read(cardRepositoryProvider)
        .insert(
          Flashcard(
            id: 'm',
            deckId: 'd1',
            question: 'Which is a programming language?',
            answer: 'Python',
            choices: const ['HTML', 'Python'],
            correctIndex: 1,
            dueAt: DateTime(2026, 11, 1),
          ),
        );

    await pumpInApp(tester, container, const ReviewScreen());
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }

    expect(find.text('HTML'), findsOneWidget);
    expect(find.text('Python'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Correct answer')), findsNothing);

    await tester.tap(find.text('Which is a programming language?'));
    await tester.pump();

    expect(find.bySemanticsLabel(RegExp('Correct answer')), findsOneWidget);
    expect(find.text('Python'), findsOneWidget, reason: 'no repeated answer');
  });
}
