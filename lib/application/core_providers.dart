import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../data/database/app_database.dart';
import '../data/drift_transaction_runner.dart';
import '../data/local_notification_reminder_scheduler.dart';
import '../data/pdfrx_pdf_reader.dart';
import '../data/platform_app_settings.dart';
import '../data/platform_deck_file_picker.dart';
import '../data/platform_deck_sharer.dart';
import '../data/platform_image_picker.dart';
import '../data/platform_pdf_file_picker.dart';
import '../data/repositories/drift_card_repository.dart';
import '../data/repositories/drift_draft_repository.dart';
import '../data/repositories/drift_library_repository.dart';
import '../data/repositories/drift_review_log_repository.dart';
import '../data/sample_data.dart';
import '../data/seed.dart';
import '../domain/app_settings.dart';
import '../domain/deck_file_picker.dart';
import '../domain/deck_sharer.dart';
import '../domain/image_picker.dart';
import '../domain/pdf_document.dart';
import '../domain/pdf_file_picker.dart';
import '../domain/reminder_scheduler.dart';
import '../domain/repositories.dart';
import 'services.dart';

/// The app database. Invalidating it closes the current database and opens a
/// fresh one, which is how startup Retry recovers from a failed open.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(
    driftDatabase(
      name: 'mindstack',
      // The application support directory, not the default documents
      // directory, so the file does not appear in the user's Documents folder
      // on desktop platforms.
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    ),
  );
  // Provider disposal is synchronous, so the asynchronous close is started
  // here and deliberately not awaited.
  ref.onDispose(() => unawaited(db.close()));
  return db;
});

/// The rows stored the first time the app runs on an empty database.
final seedDataProvider = Provider<SeedData>(
  (ref) => buildSampleData(ref.watch(clockProvider).now()),
);

/// Courses and decks.
final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => DriftLibraryRepository(ref.watch(databaseProvider)),
);

/// Flashcards.
final cardRepositoryProvider = Provider<CardRepository>(
  (ref) => DriftCardRepository(ref.watch(databaseProvider)),
);

/// OCR drafts.
final draftRepositoryProvider = Provider<DraftRepository>(
  (ref) => DriftDraftRepository(ref.watch(databaseProvider)),
);

/// The review log.
final reviewLogRepositoryProvider = Provider<ReviewLogRepository>(
  (ref) => DriftReviewLogRepository(ref.watch(databaseProvider)),
);

/// Runs several repository calls as one atomic unit.
final transactionRunnerProvider = Provider<TransactionRunner>(
  (ref) => DriftTransactionRunner(ref.watch(databaseProvider)),
);

final deckFilePickerProvider = Provider<DeckFilePicker>(
  (ref) => const PlatformDeckFilePicker(),
);

final imagePickerProvider = Provider<ImagePicker>(
  (ref) => const PlatformImagePicker(),
);

final appSettingsProvider = Provider<AppSettings>(
  (ref) => const PlatformAppSettings(),
);

final pdfFilePickerProvider = Provider<PdfFilePicker>(
  (ref) => const PlatformPdfFilePicker(),
);

final pdfReaderProvider = Provider<PdfReader>((ref) => PdfrxPdfReader());

final deckSharerProvider = Provider<DeckSharer>(
  (ref) => const PlatformDeckSharer(),
);

/// One instance for the whole app, so taps reach a single stream
final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalNotificationReminderScheduler(),
);
