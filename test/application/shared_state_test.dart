import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/cards.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/image_import.dart';
import 'package:mindstack/application/import_batch.dart';
import 'package:mindstack/application/inbox.dart';
import 'package:mindstack/application/library.dart';
import 'package:mindstack/application/ocr.dart';
import 'package:mindstack/application/quiz.dart';
import 'package:mindstack/application/review.dart';
import 'package:mindstack/application/stats.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/image_picker.dart';
import 'package:mindstack/domain/models/flashcard.dart';
import 'package:mindstack/domain/text_recognizer.dart';

import '../support/container.dart';
import '../support/fakes.dart';

/// One camera photo of a slide with four question/answer pairs.
const _slide = RecognizedText([
  RecognizedBlock('Q: What is osmosis?\nA: Water moving across a membrane'),
  RecognizedBlock('Q: What is diffusion?\nA: Particles spreading out'),
  RecognizedBlock('Q: What is a cell?\nA: The basic unit of life'),
  RecognizedBlock('Q: What is ATP?\nA: The cell energy carrier'),
]);

/// Polls [provider], which a listener keeps alive, until [test] holds for
/// its data. Nothing is re-read or invalidated, so a screen that stopped
/// following the database would never reach the expected value.
Future<T> _until<T>(
  ProviderContainer container,
  ProviderListenable<AsyncValue<T>> provider,
  bool Function(T value) test, {
  required String reason,
}) async {
  for (var i = 0; i < 200; i++) {
    final value = container.read(provider);
    if (value.hasValue && test(value.requireValue)) return value.requireValue;
    // requireValue rethrows a load error with its stack trace.
    if (value.hasError) return value.requireValue;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  fail('$reason: last value was ${container.read(provider)}');
}

/// An empty database (no sample data) with OCR returning [_slide] and one
/// empty deck "Biology"; returns the container and the deck id.
Future<(ProviderContainer, String)> _setUp() async {
  final container = makeContainer(
    overrides: [
      imagePickerProvider.overrideWithValue(
        FakeImagePicker([
          ImagesPicked([const FakePickedImage('/tmp/slide.jpg')]),
        ]),
      ),
      textRecognizerFactoryProvider.overrideWithValue(
        () => FakeTextRecognizer([_slide]),
      ),
    ],
  );
  final library = container.read(libraryCommandsProvider);
  final course = await library.createCourse(
    title: 'Biology 101',
    examDate: DateTime(2026, 12, 20),
  );
  final deck = await library.createDeck(courseId: course, title: 'Biology');
  return (container, deck);
}

/// Subscribes to what every screen reads, the way the mounted screens do.
void _watchEveryScreen(ProviderContainer container, String deckId) {
  for (final provider in <ProviderListenable<Object?>>[
    draftsProvider, // Inbox
    lastImportProvider, // Inbox: last import
    coursesProvider, // Library
    decksProvider, // Library, Stats
    deckStatsProvider, // Library: counts and mastery
    deckCardsProvider(deckId), // Deck Editor
    allCardsProvider, // Review: current card
    reviewProvider, // Review
    quizProvider, // Quiz
    reviewLogsProvider, // Stats
    streakProvider, // Stats
    weakestCardsProvider, // Stats
    masteryByDeckProvider, // Stats
  ]) {
    final sub = container.listen(provider, (_, _) {});
    addTearDown(sub.close);
  }
}

Set<String> _questions(Iterable<Flashcard> cards) => {
  for (final c in cards) c.question,
};

void main() {
  test('saving OCR drafts into a deck updates Library, Deck Editor, Review, '
      'Quiz and Stats', () async {
    final (container, deck) = await _setUp();
    _watchEveryScreen(container, deck);

    // Before: an empty deck, so Review has nothing due and Quiz is empty.
    await _until(
      container,
      quizProvider,
      (q) => q.questions.isEmpty,
      reason: 'Quiz starts empty',
    );
    await _until(
      container,
      reviewProvider,
      (r) => r.cardIds.isEmpty,
      reason: 'Review starts empty',
    );

    // OCR import: one camera photo becomes four drafts in the Inbox.
    final imported = await container
        .read(imageImportProvider.notifier)
        .import(ImageImportKind.camera);
    expect(imported, isA<ImageImportSucceeded>());
    final drafts = await _until(
      container,
      draftsProvider,
      (d) => d.length == 4,
      reason: 'Inbox lists the OCR drafts',
    );
    expect(drafts.every((d) => d.source == CardSource.photo), isTrue);
    expect(
      container.read(lastImportProvider)!.remainingIn(drafts),
      hasLength(4),
    );
    final draftQuestions = {for (final d in drafts) d.question};

    // THE ONE ACTION: Save selected (4) to Biology.
    final saved = await container
        .read(inboxCommandsProvider)
        .saveSelectedTo(deck);
    expect(saved, 4);

    // Inbox: the drafts left, so "Discard these" has nothing left to offer.
    final left = await _until(
      container,
      draftsProvider,
      (d) => d.isEmpty,
      reason: 'Inbox empties',
    );
    expect(container.read(lastImportProvider)!.remainingIn(left), isEmpty);

    // Library: the deck row shows 4 cards.
    await _until(
      container,
      deckStatsProvider,
      (stats) => stats[deck]?.cardCount == 4,
      reason: 'Library card count',
    );

    // Deck Editor: the four cards are listed.
    final deckCards = await _until(
      container,
      deckCardsProvider(deck),
      (cards) => cards.length == 4,
      reason: 'Deck Editor list',
    );
    expect(_questions(deckCards), draftQuestions);

    // Review: opening the tab builds the due queue from the database.
    await container.read(reviewProvider.notifier).start();
    final review = await _until(
      container,
      reviewProvider,
      (r) => r.cardIds.length == 4,
      reason: 'Review queue',
    );
    expect(review.cardIds.toSet(), {for (final c in deckCards) c.id});

    // Quiz: four cards are enough, so opening the tab now builds a quiz.
    container.read(quizProvider.notifier).refreshIfIdle();
    final quiz = await _until(
      container,
      quizProvider,
      (q) => q.questions.length == 4,
      reason: 'Quiz availability',
    );
    expect({for (final q in quiz.questions) q.prompt}, _questions(deckCards));

    // Stats: the deck's bar counts the new cards.
    final mastery = await _until(
      container,
      masteryByDeckProvider,
      (decks) => decks.any((d) => d.deckId == deck && d.cardCount == 4),
      reason: 'Stats mastery by deck',
    );
    expect(mastery.single.title, 'Biology');
  });

  test('a rating in Review reaches Stats, Library and Deck Editor', () async {
    final (container, deck) = await _setUp();
    _watchEveryScreen(container, deck);
    await container
        .read(imageImportProvider.notifier)
        .import(ImageImportKind.camera);
    await container.read(inboxCommandsProvider).saveSelectedTo(deck);
    await container.read(reviewProvider.notifier).start();
    final queue = await _until(
      container,
      reviewProvider,
      (r) => r.cardIds.length == 4,
      reason: 'Review queue',
    );

    await container.read(reviewProvider.notifier).rate(Rating.again);

    final rated = queue.cardIds.first;
    final streak = await _until(
      container,
      streakProvider,
      (s) => s.current == 1,
      reason: 'Stats streak',
    );
    expect(streak.days.last, isTrue);
    await _until(
      container,
      weakestCardsProvider,
      (cards) => cards.length == 1 && cards.single.id == rated,
      reason: 'Stats weakest cards',
    );
    final card = (await _until(
      container,
      deckCardsProvider(deck),
      (cards) => cards.any((c) => c.id == rated && c.dueAt != _addedAt),
      reason: 'Deck Editor shows the new schedule',
    )).firstWhere((c) => c.id == rated);
    expect(card.repetitions, 0);
    await _until(
      container,
      deckStatsProvider,
      (stats) => stats[deck]?.cardCount == 4,
      reason: 'Library still counts 4 cards',
    );
  });

  test(
    'screens follow the database itself, not the command that wrote it',
    () async {
      final (container, deck) = await _setUp();
      _watchEveryScreen(container, deck);
      await _until(
        container,
        deckStatsProvider,
        (s) => s[deck]?.cardCount == 0,
        reason: 'empty deck',
      );

      // A write straight to the repository, bypassing every command class.
      await container
          .read(cardRepositoryProvider)
          .insert(
            Flashcard(
              id: 'direct',
              deckId: deck,
              question: 'Written directly',
              answer: 'Still shown',
              dueAt: _addedAt,
            ),
          );

      await _until(
        container,
        deckStatsProvider,
        (s) => s[deck]?.cardCount == 1,
        reason: 'Library count',
      );
      await _until(
        container,
        deckCardsProvider(deck),
        (cards) => _questions(cards).contains('Written directly'),
        reason: 'Deck Editor list',
      );
      await _until(
        container,
        allCardsProvider,
        (cards) => cards.length == 1,
        reason: 'Review and Quiz card source',
      );
    },
  );
}

/// The fixed clock time in makeContainer: when cards are added, they are due.
final _addedAt = DateTime(2026, 11, 4, 12);
