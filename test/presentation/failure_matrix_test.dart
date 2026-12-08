// The user-visible cells of the failure matrix in docs/phase4/failure-matrix.md
// that other test files do not already cover. Each test names its row.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/cards.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/image_import.dart';
import 'package:mindstack/application/library.dart';
import 'package:mindstack/application/ocr.dart';
import 'package:mindstack/application/pdf_import.dart';
import 'package:mindstack/application/services.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/data/repositories/drift_draft_repository.dart';
import 'package:mindstack/domain/deck_file_picker.dart';
import 'package:mindstack/domain/deck_sharer.dart';
import 'package:mindstack/domain/failures.dart';
import 'package:mindstack/domain/image_picker.dart';
import 'package:mindstack/domain/mindstack_file.dart';
import 'package:mindstack/domain/models/draft_card.dart';
import 'package:mindstack/domain/pdf_file_picker.dart';
import 'package:mindstack/domain/reminder_scheduler.dart';
import 'package:mindstack/domain/repositories.dart';
import 'package:mindstack/domain/text_recognizer.dart';
import 'package:mindstack/presentation/screens/deck_editor_screen.dart';
import 'package:mindstack/presentation/screens/inbox_screen.dart';
import 'package:mindstack/presentation/widgets/app_gate.dart';
import 'package:mindstack/presentation/widgets/reminder_sheet.dart';

import '../support/container.dart';
import '../support/fakes.dart';
import '../support/pump.dart';

const _cardText = 'Q: What is osmosis?\nA: Water movement';
const _storageFullMessage =
    'Your phone is out of storage. Free up some space and try again.';

StorageFull _diskFull() => StorageFull(
  const FileSystemException('write failed', '/data/mindstack.sqlite'),
  StackTrace.current,
);

/// Delegates to the real repository but fails the first [insertAll] with
/// [error].
final class _FailingInsertDrafts implements DraftRepository {
  _FailingInsertDrafts(this._inner, this.error);

  final DraftRepository _inner;
  final Object error;
  int failures = 1;

  @override
  Future<void> insertAll(List<DraftCard> drafts) async {
    if (failures > 0) {
      failures--;
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return _inner.insertAll(drafts);
  }

  @override
  Stream<List<DraftCard>> watchAll() => _inner.watchAll();

  @override
  Future<List<DraftCard>> selected() => _inner.selected();

  @override
  Future<void> toggleSelected(String id) => _inner.toggleSelected(id);

  @override
  Future<void> updateText(
    String id, {
    required String question,
    required String answer,
    List<String> choices = const [],
    int? correctIndex,
  }) => _inner.updateText(
    id,
    question: question,
    answer: answer,
    choices: choices,
    correctIndex: correctIndex,
  );

  @override
  Future<void> delete(Iterable<String> ids) => _inner.delete(ids);

  @override
  Future<void> clear() => _inner.clear();
}

/// A picker that throws [error] on the first pick, then returns [file].
final class _BrokenPdfPicker implements PdfFilePicker {
  _BrokenPdfPicker(this.error, this.file);

  final Object error;
  final PickedPdf? file;
  int picks = 0;

  @override
  Future<PickedPdf?> pick() async {
    if (picks++ == 0) Error.throwWithStackTrace(error, StackTrace.current);
    return file;
  }
}

/// A picker that throws [error] on the first pick, then returns [file].
final class _BrokenDeckPicker implements DeckFilePicker {
  _BrokenDeckPicker(this.error, this.file);

  final Object error;
  final PickedDeckFile? file;
  int picks = 0;

  @override
  Future<PickedDeckFile?> pick() async {
    if (picks++ == 0) Error.throwWithStackTrace(error, StackTrace.current);
    return file;
  }
}

/// Throws the queued errors in order, then shares successfully.
final class _FakeSharer implements DeckSharer {
  _FakeSharer([List<Object> errors = const []]) : _errors = [...errors];

  final List<Object> _errors;
  final List<String> shared = [];

  @override
  Future<void> share(MindstackFile file, {required String fileName}) async {
    if (_errors.isNotEmpty) {
      Error.throwWithStackTrace(_errors.removeAt(0), StackTrace.current);
    }
    shared.add(fileName);
  }
}

/// Pumps the Inbox on a tall screen so every import control is built.
Future<ProviderContainer> _pumpInbox(
  WidgetTester tester, {
  List<Override> overrides = const [],
  RecordingLogger? logger,
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = makeContainer(
    overrides: [
      if (logger != null) loggerProvider.overrideWithValue(logger),
      ...overrides,
    ],
  );
  await pumpInApp(tester, container, const InboxScreen());
  await tester.pumpAndSettle();
  return container;
}

/// Lets database writes finish and their stream updates reach the widgets.
Future<void> _settleDb(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('Import read error', () {
    testWidgets('a crashed image picker shows a plain message and Try again '
        'opens it again', (tester) async {
      final logger = RecordingLogger();
      final picker = FakeImagePicker([
        PlatformException(code: 'no_activity', message: 'secret internals'),
        ImagesPicked([const FakePickedImage('/tmp/shot.png')]),
      ]);
      await _pumpInbox(
        tester,
        logger: logger,
        overrides: [
          imagePickerProvider.overrideWithValue(picker),
          textRecognizerFactoryProvider.overrideWithValue(
            () => FakeTextRecognizer([
              const RecognizedText([RecognizedBlock(_cardText)]),
            ]),
          ),
        ],
      );

      await tester.tap(find.text('Screenshots'));
      await tester.pumpAndSettle();

      expect(find.text(kImageImportFailureMessage), findsOneWidget);
      expect(find.textContaining('secret internals'), findsNothing);
      expect(logger.errors.single.message, 'Image picker failed');

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(picker.galleryCalls, 2);
      expect(find.text(kImageImportFailureMessage), findsNothing);
      expect(find.text('What is osmosis?'), findsOneWidget);
    });

    testWidgets('an image that cannot be opened asks for another one', (
      tester,
    ) async {
      await _pumpInbox(
        tester,
        overrides: [
          imagePickerProvider.overrideWithValue(
            FakeImagePicker([
              ImagesPicked([const FakePickedImage('/tmp/broken.png')]),
            ]),
          ),
          textRecognizerFactoryProvider.overrideWithValue(
            () => FakeTextRecognizer([
              const RecognitionFailure(RecognitionFailureKind.unreadable),
            ]),
          ),
        ],
      );

      await tester.tap(find.text('Take a picture'));
      await tester.pumpAndSettle();

      expect(
        find.text("This image couldn't be opened. Try another one."),
        findsOneWidget,
      );
      expect(find.text('Take another picture'), findsOneWidget);
    });

    testWidgets('a crashed PDF picker offers Retry, which opens the picker '
        'again', (tester) async {
      final picker = _BrokenPdfPicker(StateError('secret internals'), null);
      await _pumpInbox(
        tester,
        overrides: [pdfFilePickerProvider.overrideWithValue(picker)],
      );

      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();

      expect(find.text(kPdfImportFailureMessage), findsOneWidget);
      expect(find.textContaining('secret internals'), findsNothing);

      await tester.tap(find.text('Retry import'));
      await tester.pumpAndSettle();

      expect(picker.picks, 2);
    });

    testWidgets('a crashed deck file picker offers Retry, which opens the '
        'picker again and imports', (tester) async {
      final picker = _BrokenDeckPicker(
        StateError('secret internals'),
        FakeDeckFile.text(
          const MindstackFile(
            deckTitle: 'Biology',
            cards: [MindstackCard(question: 'What is DNA?', answer: 'Genes')],
          ).encode(),
        ),
      );
      await _pumpInbox(
        tester,
        overrides: [deckFilePickerProvider.overrideWithValue(picker)],
      );

      await tester.tap(find.text('Import a shared deck (.mindstack)'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't open the file picker."), findsOneWidget);
      expect(find.textContaining('secret internals'), findsNothing);

      await tester.tap(find.text('Retry import'));
      await tester.pumpAndSettle();

      expect(picker.picks, 2);
      expect(find.text("Couldn't open the file picker."), findsNothing);
      expect(find.text('What is DNA?'), findsOneWidget);
    });

    testWidgets('a file that is not a deck offers another file but no Retry', (
      tester,
    ) async {
      await _pumpInbox(
        tester,
        overrides: [
          deckFilePickerProvider.overrideWithValue(
            FakeDeckFilePicker([FakeDeckFile.text('not json at all')]),
          ),
        ],
      );

      await tester.tap(find.text('Import a shared deck (.mindstack)'));
      await tester.pumpAndSettle();

      expect(find.text("This file couldn't be read"), findsOneWidget);
      expect(find.text('Retry import'), findsNothing);
      expect(find.text('Choose another file'), findsOneWidget);
    });
  });

  group('OCR engine missing', () {
    testWidgets('images say text recognition is not available', (tester) async {
      await _pumpInbox(
        tester,
        overrides: [
          imagePickerProvider.overrideWithValue(
            FakeImagePicker([
              ImagesPicked([const FakePickedImage('/tmp/shot.png')]),
            ]),
          ),
          textRecognizerFactoryProvider.overrideWithValue(
            () => FakeTextRecognizer([
              const RecognitionFailure(
                RecognitionFailureKind.engineUnavailable,
              ),
            ]),
          ),
        ],
      );

      await tester.tap(find.text('Screenshots'));
      await tester.pumpAndSettle();

      expect(
        find.text('Text recognition is not available on this device.'),
        findsOneWidget,
      );
      expect(find.text('Choose other images'), findsOneWidget);
    });
  });

  group('Storage full', () {
    testWidgets('an image import that cannot save its drafts says the phone '
        'is out of storage', (tester) async {
      await _pumpInbox(
        tester,
        overrides: [
          imagePickerProvider.overrideWithValue(
            FakeImagePicker([
              ImagesPicked([const FakePickedImage('/tmp/shot.png')]),
            ]),
          ),
          textRecognizerFactoryProvider.overrideWithValue(
            () => FakeTextRecognizer([
              const RecognizedText([RecognizedBlock(_cardText)]),
            ]),
          ),
          draftRepositoryProvider.overrideWith(
            (ref) => _FailingInsertDrafts(
              DriftDraftRepository(ref.watch(databaseProvider)),
              _diskFull(),
            ),
          ),
        ],
      );

      await tester.tap(find.text('Screenshots'));
      await tester.pumpAndSettle();

      expect(find.text(_storageFullMessage), findsOneWidget);
      expect(find.text('What is osmosis?'), findsNothing);
    });

    testWidgets('a deck import that cannot save says so and keeps Retry, '
        'which works once there is space', (tester) async {
      await _pumpInbox(
        tester,
        overrides: [
          deckFilePickerProvider.overrideWithValue(
            FakeDeckFilePicker([
              FakeDeckFile.text(
                const MindstackFile(
                  deckTitle: 'Biology',
                  cards: [
                    MindstackCard(question: 'What is DNA?', answer: 'Genes'),
                  ],
                ).encode(),
              ),
            ]),
          ),
          draftRepositoryProvider.overrideWith(
            (ref) => _FailingInsertDrafts(
              DriftDraftRepository(ref.watch(databaseProvider)),
              _diskFull(),
            ),
          ),
        ],
      );

      await tester.tap(find.text('Import a shared deck (.mindstack)'));
      await tester.pumpAndSettle();

      expect(find.text(_storageFullMessage), findsOneWidget);

      await tester.tap(find.text('Retry import'));
      await tester.pumpAndSettle();

      expect(find.text(_storageFullMessage), findsNothing);
      expect(find.text('What is DNA?'), findsOneWidget);
    });

    testWidgets('startup on a full disk says so and offers Retry', (
      tester,
    ) async {
      final container = makeContainer(
        overrides: [
          appStartupProvider.overrideWith((ref) async => throw _diskFull()),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: AppGate(child: Text('app is open'))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("MindStack couldn't open your data."), findsOneWidget);
      expect(find.text(_storageFullMessage), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('Share failure', () {
    Future<_FakeSharer> pumpEditor(
      WidgetTester tester,
      List<Object> errors, {
      RecordingLogger? logger,
    }) async {
      final sharer = _FakeSharer(errors);
      final container = makeContainer(
        overrides: [
          deckSharerProvider.overrideWithValue(sharer),
          if (logger != null) loggerProvider.overrideWithValue(logger),
        ],
      );
      final deckId = (await tester.runAsync(() async {
        await container.read(appStartupProvider.future);
        final library = container.read(libraryCommandsProvider);
        final course = await library.createCourse(
          title: 'Course',
          examDate: DateTime(2026, 12, 1),
        );
        final id = await library.createDeck(courseId: course, title: 'Deck');
        await container
            .read(cardCommandsProvider)
            .addCard(deckId: id, question: 'Q1', answer: 'A1');
        return id;
      }))!;
      await pumpInApp(tester, container, DeckEditorScreen(deckId: deckId));
      await _settleDb(tester);
      return sharer;
    }

    Future<void> share(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More deck actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share deck'));
      await _settleDb(tester);
    }

    testWidgets('a failed share shows a plain message, logs the detail, and '
        'Retry shares again', (tester) async {
      final logger = RecordingLogger();
      final sharer = await pumpEditor(tester, [
        PlatformException(code: 'share_failed', message: 'secret internals'),
      ], logger: logger);

      await share(tester);

      expect(find.text(kShareFailureMessage), findsOneWidget);
      expect(find.textContaining('secret internals'), findsNothing);
      expect(logger.errors.single.message, 'Deck export failed');

      await tester.tap(find.text('Retry'));
      await _settleDb(tester);

      expect(sharer.shared, ['Deck']);
    });

    testWidgets('no space for the deck file says the phone is out of storage', (
      tester,
    ) async {
      await pumpEditor(tester, [_diskFull()]);

      await share(tester);

      expect(find.text(_storageFullMessage), findsOneWidget);
    });
  });

  group('Permission denied', () {
    testWidgets('a notification permission request that crashes shows the '
        'save error and leaves the reminder off', (tester) async {
      final scheduler = _ThrowingPermissionScheduler();
      final container = makeContainer(
        overrides: [reminderSchedulerProvider.overrideWithValue(scheduler)],
      );
      await tester.runAsync(() => container.read(appStartupProvider.future));
      await pumpInApp(
        tester,
        container,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showReminderSheet(context),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settleDb(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch));
      await _settleDb(tester);
      await tester.pumpAndSettle();

      expect(find.text("Couldn't save. Please try again."), findsOneWidget);
      expect(find.textContaining('secret internals'), findsNothing);
      expect(scheduler.schedules, 0);
    });
  });
}

/// Asking for notification permission throws, as a broken plugin would.
final class _ThrowingPermissionScheduler implements ReminderScheduler {
  int schedules = 0;

  @override
  Future<ReminderPermission> requestPermission() async =>
      throw PlatformException(code: 'error', message: 'secret internals');

  @override
  Stream<void> get taps => const Stream.empty();

  @override
  Future<ReminderPermission> permission() async => ReminderPermission.denied;

  @override
  Future<void> scheduleDaily(int minutesAfterMidnight) async => schedules++;

  @override
  Future<void> cancel() async {}

  @override
  Future<bool> launchedFromReminder() async => false;
}
