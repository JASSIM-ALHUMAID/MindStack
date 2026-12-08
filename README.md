# MindStack (SWE 463 Phase 3 prototype)

Spaced-repetition study app. Students import shared lecture decks, turn them into flashcards on the device, and review them on a schedule that ends at their exam date. Everything stays on the phone: no account, no server. OCR from screenshots, camera photos, and PDFs is planned for Phase 4.

This repository is the Phase 3 working prototype. It runs on Android (tested by the group on a physical phone). Courses, decks, cards, drafts, review history and settings are saved on the device and are still there after a restart.

## Run it

Requires Flutter 3.47.8 (Dart 3.13.7) and an Android phone or emulator.

```bash
git clone https://github.com/JASSIM-ALHUMAID/MindStack
cd MindStack
git checkout phase-3
flutter pub get
flutter run
flutter test
flutter analyze
```

Generated drift code is committed, so no build step is needed. The lockfile targets Flutter 3.47.8 stay on that version to avoid churn.

Fonts load at start-up, so after pulling changes do a full restart, not a hot reload.

## Testing

To try the Inbox import on a phone, push the sample files and use Import a shared deck:

```bash
adb push test/fixtures/mindstack/valid/ /sdcard/Download/
```

To try the PDF import, push the sample lecture PDF and tap PDF in the Inbox. Each slide shows one question format; the expected drafts are listed in [test/data/pdfrx_pdf_reader_test.dart](test/data/pdfrx_pdf_reader_test.dart).

```bash
adb push test/fixtures/pdf/mindstack-ocr-sample.pdf /sdcard/Download/
```

To try the study reminder: open Review, tap the bell, turn the reminder on and allow notifications, then set the time two or three minutes ahead. Close the app; the notification arrives at about that time (inexact, so allow a few minutes) and tapping it opens Review. Turning the reminder off cancels it. To see the blocked state, turn notifications off for MindStack in system settings and open the sheet again.

## Implemented Phase 3 features

- **Navigation:** bottom bar with Inbox, Library, Review, Quiz and Stats. The app opens on Library. Deck Editor is pushed with go_router (`/deck/:deckId`); Android back from another tab returns to Library.
- **Library (F3):** courses with days to exam, decks with card count and mastery. + Course opens the Create Course sheet (title and exam date, with validation). + Deck on a course opens the Create Deck sheet and then the new deck.
- **Deck Editor (F4):** card list, Add Card and Edit Card sheets with validation (editing keeps the card's schedule), delete a card with a confirmation and Undo, Study (reviews this deck), merge into another deck, and Share deck. Sharing writes a scheduling-free `.mindstack` file and opens the platform share sheet.
- **Inbox (F1, F2):** Screenshots, Take a picture and PDF read text on the device (OCR) and turn it into draft cards; Import a shared deck does the same for a `.mindstack` file. One import runs at a time, with a single progress row (reading image or page N of M), placeholder drafts, and Cancel for images and PDFs, which then asks Keep or Discard for the drafts found so far. Errors show a plain message with Retry, Choose another file, Choose other images or Take another picture as fits, and Open settings after a refused permission. A partial failure still imports the rest and says how many images or pages had no cards. The newest import can be thrown away at once with Discard these (with Undo). Drafts can be edited, ticked, swiped to delete (with Undo) and saved to a deck. Multiple-choice questions keep their choices, with the right one ticked. Save selected can filter decks by course, or create a new deck or course.
- **Review (F5):** refreshed due-card queue, deck filtering, saved ratings and review logs, session summaries showing count, time, pace and next due date, plus optional read-aloud for the question and revealed answer.
- **Settings:** TTS toggle, reminder switch and reminder time are saved with shared_preferences and restored at startup. Review can read the question and revealed answer aloud when TTS is enabled.
- **Study reminder:** the bell next to TTS in the Review header opens the reminder sheet. Turning it on asks for notification permission (Android 13+) and schedules a daily local notification at the chosen time; tapping it opens Review with the due cards. If permission is refused or later turned off, the sheet says so and offers Open settings. The reminder is rescheduled on every start and after a reboot. It is set on the phone, so nothing is sent anywhere.
- **Quiz (F6):** up to five multiple-choice questions built from your stored cards (the right answer plus three answers from other cards, same deck first; a multiple-choice card offers its own choices). A wrong answer is logged as "Again" for that card, so it is due in the next review. Results show score, accuracy, seconds per question and the missed cards; Review weak cards studies exactly those. With fewer than 4 cards the Quiz tab explains that more cards are needed. The quiz is rebuilt when the tab opens unless one is in progress.
- **Stats (F7):** study streak from review logs (current and best streak, plus a 28-day grid), mastery by deck weighted by card count, an exam quota planner using the course exam date with messages for invalid totals or past dates, and the 3 weakest reviewed cards with Drill now (starts Review with exactly those cards). Empty states when nothing has been reviewed yet.

## Data source

All data is local. Courses, decks, cards, Inbox drafts, and review logs are stored in a local SQLite database (Drift). The sample data in `lib/data/sample_data.dart` is seeded on the first launch only. Library, Deck Editor, Inbox, and Stats read live database queries, so they update as soon as a write completes. Review takes a fresh queue snapshot when a session starts and reads each current card live; it does not reorder the queue during a session.

## State management

flutter_riverpod is the only state-management package. The database is the single source of truth:

- **Reads:** screens watch `StreamProvider`s over live Drift queries (`coursesProvider`, `decksProvider`, `deckStatsProvider`, `deckCardsProvider`, `allCardsProvider`, `draftsProvider`, `reviewLogsProvider`). Stats values (`streakProvider`, `weakestCardsProvider`, `masteryByDeckProvider`) and the Inbox progress (`inboxActivityProvider`) are derived from those, never stored.
- **Writes:** go through command classes (`LibraryCommands`, `CardCommands`, `InboxCommands`, `ReminderCommands`); multi-step writes run in one transaction. No screen keeps its own copy of database rows, so a write shows up everywhere that reads it, whichever command made it.
- **Sessions:** Review keeps only the ids of the cards in the current session and reads each card live; Quiz builds its questions when it starts and is rebuilt when its tab opens with no quiz in progress. Both are deliberate snapshots so a session does not reshuffle while you use it.
- **Local UI state:** card flip, form text and the Stats planner inputs use `setState`/`Form`; settings use shared_preferences behind `settingsProvider`.

**Shared-state demo (one action, every screen):** import drafts in the Inbox (for example Take a picture of a slide), tap **Save selected** and choose a deck. Without any refresh:

1. Inbox: the drafts leave and the "last import" line disappears.
2. Library: the deck's card count and mastery bar update.
3. Deck Editor: the new cards are listed.
4. Review: opening the tab queues the new cards as due.
5. Quiz: with 4 or more cards, opening the tab builds a quiz from them.
6. Stats: the deck's mastery bar counts them; after rating one in Review, the streak shows 1 day and the card appears under Weakest cards.

This chain is locked by [test/application/shared_state_test.dart](test/application/shared_state_test.dart) (provider level, including a write that bypasses the commands) and [test/presentation/shared_state_flow_test.dart](test/presentation/shared_state_flow_test.dart) (through every tab). If any screen stopped following the database, these tests fail.

## Failure handling

Every essential flow fails with a plain message and, where it can help, a Retry; the raw error only goes to the log. Errors no flow catches are logged by a global handler, which shows "Something went wrong. Please try again." instead of crashing, and a widget that fails to build is replaced by a short message. A full disk is named so the user knows to free space. The app's code makes no network calls, and its own manifest asks for no internet permission (the built APK still lists it, merged in from ML Kit's libraries). Each failure, what the user sees and the test that covers it are listed in the [failure matrix](docs/phase4/failure-matrix.md).

## Responsive layout and accessibility

Every main screen lays out without overflow on a small phone (320 × 568), a large phone (412 × 915) and a tablet (800 × 1280), in portrait and landscape, at normal and double text size. Touch targets are at least 48 dp, icon-only buttons have labels, and all text passes 4.5:1 contrast. The target sizes, the per-screen checklist and the contrast fixes are in [docs/phase4/accessibility.md](docs/phase4/accessibility.md).

## Known issues

- Stats shows an empty state when there is no review history yet.
- The native share sheet is platform-owned and should be verified on Android; exported `.mindstack` content is covered by parser/encoder tests.
- OCR reads Latin script only.
- The study reminder uses inexact Android alarms, so it can arrive a few minutes late while the phone saves battery. Some phone makers stop background alarms for apps that are not exempt from battery optimisation.
- Discard these covers only the most recent import, and the app forgets which drafts that was when it restarts.
- Camera photos can still pick up text from other apps.
- PDF import reads up to 100 pages and 50 MB. Password-protected PDFs are refused. Pages with their own text are read directly; scanned pages go through OCR, one page at a time.

## Phase 3 workflow

The Phase 3 plan is in [docs/plan/phase3-plan.md](docs/plan/phase3-plan.md). Supporting submission material is in [docs/phase3](docs/phase3/), including the [feature checklist](docs/phase3/feature-checklist.md), [change log](docs/phase3/change-log.md), [contributions](docs/phase3/contributions.md), and [report draft](docs/phase3/Group03_Phase3_Prototype.md).

- One branch per task: `feat/<task>` (for example `feat/database`). Nobody pushes straight to `main`.
- Commit messages: `feat(scope): short summary`, `fix(scope): ...`, `docs: ...`, `test: ...`.
- Every change goes through a pull request that another member reviews. Mention the issue (`Closes #N`) in the PR.
- Sample `.mindstack` files for parser tests and manual import testing: [test/fixtures/mindstack](test/fixtures/mindstack/README.md).

## Folder structure

Layers import downwards only: `core` imports nothing app-level, `domain` imports `core`, `data` imports `domain` and `core`, `application` imports `data`, `domain` and `core`, `presentation` imports `application`, `domain` and `core`.

```text
lib/
  main.dart                    ProviderScope + runApp
  app.dart                     MaterialApp.router
  router.dart                  go_router routes
  route_names.dart             route paths
  theme/app_theme.dart         Material 3 theme, colors and fonts from Figma
  core/                        clock, ids, logger, dates (no app imports)
  domain/                      enums, failures, scheduler, quiz builder, streak, .mindstack file format, repository, file picker and reminder scheduler interfaces
    models/                    Course, Deck, DeckStats, Flashcard, DraftCard, ReviewLog, ReviewResult, QuizQuestion
  data/                        drift implementation of the domain interfaces
    database/                  AppDatabase, tables, converters, generated app_database.g.dart
    repositories/              drift library, card, draft and review log repositories
    drift_transaction_runner.dart, failure_mapping.dart, mappers.dart
    platform_deck_file_picker.dart, local_notification_reminder_scheduler.dart
    seed.dart, sample_data.dart
  application/                 Riverpod providers, command classes (including reminders), startup, stats, review, quiz, deck, image and PDF import notifiers, and the import activity and last-import batch the Inbox reads
  presentation/                format.dart, save_feedback.dart
    screens/                   app_shell, library, deck_editor, inbox, review, quiz, stats
    widgets/                   app_gate, async_value_view, common, create_course_sheet, create_deck_sheet, add_card_sheet (shared CardForm), edit_card_sheet, edit_draft_sheet, confirm_delete_dialog, reminder_sheet, reminder_tap_listener
assets/fonts/                  Newsreader, Inter, JetBrains Mono + licenses
test/
  domain/ data/                unit tests, and repository tests on an in-memory database
  application/                 command, review, quiz, stats, settings, startup and shared-state tests
  presentation/                widget tests
  support/                     shared test fakes, container and database helpers
  fixtures/mindstack/          sample .mindstack files
  fixtures/pdf/                sample lecture PDF for the PDF import
android/ ios/ web/ ...         platform folders generated by flutter create
```

## Packages

| Package              | Purpose                                                      | License      | Status       |
| -------------------- | ------------------------------------------------------------ | ------------ | ------------ |
| flutter_riverpod     | Shared state management (the only third-party state package) | MIT          | In use       |
| go_router            | Navigation and routes                                        | BSD-3-Clause | In use       |
| fl_chart             | Progress charts (mastery by deck)                            | MIT          | In use       |
| lucide_icons_flutter | Lucide icons, the same set as the Figma file                 | MIT          | In use       |
| drift                | Type-safe SQLite database                                    | MIT          | In use       |
| drift_flutter        | Opens the drift database on Android, iOS and desktop         | MIT          | In use       |
| path_provider        | Finds the app's storage folder for the database file         | BSD-3-Clause | In use       |
| sqlite3              | Reads SQLite error codes to show clear save errors           | MIT          | In use       |
| uuid                 | Generates unique ids                                         | MIT          | In use       |
| shared_preferences   | Saves TTS and reminder settings                              | BSD-3-Clause | In use       |
| file_picker          | Picks `.mindstack` files to import                           | MIT          | In use       |
| share_plus           | Opens the platform share sheet for `.mindstack` exports      | BSD-3-Clause | In use       |
| flutter_tts          | Reads review questions and answers aloud on request          | MIT          | In use       |
| google_mlkit_text_recognition | On-device English text recognition (OCR)              | MIT          | In use       |
| image_picker         | Picks gallery screenshots and camera photos for OCR          | BSD-3-Clause | In use       |
| url_launcher         | Opens the app's settings page after a permission refusal     | BSD-3-Clause | In use       |
| pdfrx                | Reads lecture PDFs: page text, and page images for OCR       | MIT          | In use       |
| flutter_local_notifications | Schedules the daily study reminder on the device      | BSD-3-Clause | In use       |
| timezone             | Keeps the reminder at the same local time across time zones and daylight saving | BSD-2-Clause | In use |
| flutter_timezone     | Reads the phone's time zone name for the reminder            | Apache-2.0   | In use       |
| flutter_lints        | Lint rules                                                   | BSD-3-Clause | In use (dev) |
| drift_dev            | Generates the drift database code                            | MIT          | In use (dev) |
| build_runner         | Runs the code generators                                     | BSD-3-Clause | In use (dev) |

The generated drift code (`lib/data/database/app_database.g.dart`) is committed, so a fresh checkout runs after `flutter pub get` with no build step. After changing a table, run `dart run build_runner build --delete-conflicting-outputs` and commit the result.

flutter_local_notifications needs core library desugaring and `compileSdk` 37 in `android/app/build.gradle.kts`; Gradle installs Android platform 37 on the first build if it is missing. The target and minimum SDK are unchanged.

OCR uses Google ML Kit on the device and reads Latin script only, so English notes and slides work but Arabic text is not recognised. Android is the verified OCR target; on iOS, ML Kit's Latin OCR resources bundle must be added to the Runner target before OCR works.

## Fonts and icons

The app bundles the three fonts used in the Figma file, so it works offline:

| Font                    | Used for                         | License                   |
| ----------------------- | -------------------------------- | ------------------------- |
| Newsreader SemiBold     | Screen and card titles           | SIL Open Font License 1.1 |
| JetBrains Mono          | Small uppercase labels and pills | SIL Open Font License 1.1 |
| Inter (Regular, Medium) | Body text and buttons            | SIL Open Font License 1.1 |

The files in `assets/fonts/` are static weights cut from the Google Fonts variable fonts; each font's license is next to it (`OFL-*.txt`). Icons are Lucide icons (lucide.dev, ISC License), the same set used in the Figma file, provided by the lucide_icons_flutter package (MIT).

## Design

Figma: https://www.figma.com/design/KAn2gOCkXUHv5M9FcC4rlW/SWE463?node-id=0-1&p=f&t=ej3erY94YMC1eWmT-0

## AI use disclosure

Claude (Anthropic) was used in this project. It was used to enhance the overall design and architecture of the project, and it helped in creating the tests.

## Team

SWE 463, Group 03

| Name               | Student ID |
| ------------------ | ---------- |
| Firas Almashama    | 202263160  |
| Jassim Alhumaid    | 202257400  |
| Muhannad AlMelaifi | 202253960  |
| Ibrahim Almuhanna  | 202178330  |
