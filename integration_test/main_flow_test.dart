// The main user flow, end to end on a device or emulator:
// import -> edit draft -> save -> study -> rate -> stats.
//
// Run with an emulator or phone connected:
//   flutter test integration_test/main_flow_test.dart
//
// The real app, screens, providers and database code run. Two things are
// replaced so the test needs no taps outside the app: the system file
// picker returns a shared deck held in memory, and the database is in
// memory, so the user's data on the device is not touched.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mindstack/app.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/data/seed.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/mindstack_file.dart';
import 'package:mindstack/domain/models/course.dart';
import 'package:mindstack/domain/models/deck.dart';

import '../test/support/fakes.dart';
import '../test/support/test_database.dart';

/// A shared deck with one card, as a classmate would send it.
final _sharedDeck = const MindstackFile(
  deckTitle: 'Genetics notes',
  cards: [
    MindstackCard(
      question: 'What is DNA?',
      answer: 'The molecule that carries genes',
      source: CardSource.shared,
    ),
  ],
).encode();

/// One empty deck to save into, and nothing else.
SeedData _seed(DateTime now) => SeedData(
  courses: [
    Course(
      id: 'c1',
      title: 'Biology 101',
      examDate: now.add(const Duration(days: 30)),
    ),
  ],
  decks: const [Deck(id: 'd1', courseId: 'c1', title: 'Biology')],
  cards: const [],
  drafts: const [],
);

/// Waits for database writes and the screens they update.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await settle(tester);
}

/// Scrolls the screen on top until [finder] is on screen. Lists build only
/// what is near the screen, so a widget further down may not exist yet.
Future<void> bringIntoView(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Taps [finder] after scrolling it into view. A SnackBar from the previous
/// step (for example "1 draft imported") can cover a button at the bottom,
/// so open SnackBars are dismissed first, as a user would wait them out.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  for (final messenger in tester.stateList<ScaffoldMessengerState>(
    find.byType(ScaffoldMessenger),
  )) {
    messenger.removeCurrentSnackBar();
  }
  await tester.pumpAndSettle();
  await bringIntoView(tester, finder);
  await tester.tap(finder);
  await settle(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('import, edit, save, study, rate and see it in Stats', (
    tester,
  ) async {
    final picker = FakeDeckFilePicker([FakeDeckFile.text(_sharedDeck)]);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) {
          final db = openTestDatabase();
          ref.onDispose(db.close);
          return db;
        }),
        seedDataProvider.overrideWithValue(_seed(DateTime.now())),
        deckFilePickerProvider.overrideWithValue(picker),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MindStackApp(),
      ),
    );
    await settle(tester);

    // A fresh install shows the welcome tour first; skip it. (On a device
    // where it was already seen, the app goes straight to Library.)
    if (find.text('Skip').evaluate().isNotEmpty) {
      expect(find.text('WELCOME · 1 OF 5'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await settle(tester);
      expect(find.text('Skip'), findsNothing);
    }

    // The app opens on Library with the empty deck.
    expect(find.text('COURSES AND DECKS'), findsOneWidget);
    expect(find.text('0 CARDS'), findsOneWidget);

    // 1. Import: a shared deck becomes a draft in the Inbox.
    await openTab(tester, 'INBOX');
    await tapVisible(tester, find.text('Import a shared deck (.mindstack)'));
    expect(picker.picks, 1);
    expect(find.text('What is DNA?'), findsOneWidget);
    await bringIntoView(tester, find.text('Save selected (1) to a deck'));
    expect(find.text('Save selected (1) to a deck'), findsOneWidget);

    // 2. Edit the draft's question.
    await tapVisible(tester, find.text('EDIT'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Question'),
      'What does DNA carry?',
    );
    await tapVisible(tester, find.text('Save changes'));
    expect(find.text('What does DNA carry?'), findsOneWidget);
    expect(find.text('What is DNA?'), findsNothing);

    // 3. Save it into the Biology deck.
    await tapVisible(tester, find.text('Save selected (1) to a deck'));
    await tester.tap(find.text('Biology').last);
    await settle(tester);
    expect(find.textContaining('saved to'), findsOneWidget);
    expect(find.text('No drafts yet. Import something above.'), findsOneWidget);

    await openTab(tester, 'LIBRARY');
    await bringIntoView(tester, find.text('1 CARD'));
    expect(find.text('1 CARD'), findsOneWidget);

    // 4. Study: the new card is due in Review; reveal the answer.
    await openTab(tester, 'REVIEW');
    expect(find.text('What does DNA carry?'), findsOneWidget);
    await tapVisible(tester, find.text('What does DNA carry?'));
    expect(find.text('The molecule that carries genes'), findsOneWidget);

    // 5. Rate it Good; the session is then complete.
    await tapVisible(tester, find.text('Good'));
    expect(
      find.textContaining('COMPLETE', skipOffstage: false),
      findsOneWidget,
    );

    // 6. Stats counts today's review as a one-day streak.
    await openTab(tester, 'STATS');
    await bringIntoView(tester, find.text('BEST: 1 DAY'));
    expect(find.text('BEST: 1 DAY'), findsOneWidget);
  });
}
