# MindStack

MindStack is a spaced-repetition study app for university students who revise from lecture slides, screenshots and PDFs. It reads the material on the phone, turns it into editable flashcards, and schedules reviews up to the course exam date. Everything stays on the device: no account, no server, no network call.

SWE 463 Phase 4 final submission, Group 03. Platform: Android. Git tag `final-submission` (commit `fd317e0`). Release APK `Group03_Phase4.apk` (116 MB), submitted on Blackboard.

## Features

All eight approved essential features (F1 to F8) work end to end on stored data, and the optional welcome tour (O1) is complete. No essential feature is a mock-up or a placeholder, and no approved scope was removed. F1 was deferred in Phase 3 and finished in Phase 4. The app opens on Library, and system back from another tab returns to Library.

| ID | Feature | Type | Status |
| --- | --- | --- | --- |
| F1 | Import study material and read it on the device with OCR (screenshots, camera photos, PDF pages) | Essential | Completed |
| F2 | Review draft cards, tick the ones to keep, save them to a deck | Essential | Completed |
| F3 | Create courses with an exam date and see days to exam | Essential | Completed |
| F4 | Browse decks with mastery; add, edit and delete cards | Essential | Completed |
| F5 | Spaced-repetition review with Again/Hard/Good/Easy and read-aloud | Essential | Completed |
| F6 | Multiple-choice quiz built from the stored cards | Essential | Completed |
| F7 | Progress: streak, mastery by deck, exam planner, weakest cards | Essential | Completed |
| F8 | Merge decks, share a deck (`.mindstack`, no scheduling data), import a shared deck | Essential | Completed |
| O1 | Welcome tour on first launch, replayable from the Library header | Optional | Completed |

How the main flows behave:

- **Import and drafts:** one import at a time, one progress row (`READING IMAGE n OF m` / `PAGE n OF m`), and Cancel then Keep or Discard. PDF pages with text are read directly; scanned pages go through OCR. Failures show a plain message with Retry and Choose another, and a refused permission offers Open settings; a partial import still saves the rest and says how many images or pages had no cards. Drafts can be edited, ticked, swiped to delete with Undo and saved to a deck, and Save selected can create a new deck or course. Multiple-choice drafts keep their choices with the right one ticked.
- **Review and Quiz:** a fresh due queue per session, deck filtering, and a rating and log per card. The summary shows count, time, pace and next due date; read-aloud reads the question and answer, and a deleted card shows Skip. Quiz builds up to five questions when the tab opens, each with four choices (a multiple-choice card uses its own), logs a miss as Again, and shows score, accuracy, seconds per question and missed cards.
- **Reminder and Stats:** the bell in Review sets a daily local notification (permission on Android 13+, opens Review when tapped, rescheduled after a reboot, blocked state offers Open settings). Stats shows the streak and 28-day grid, mastery by deck, an exam planner with inline validation, and the three weakest cards with Drill now.

## Screenshots

From the release build on an Android phone.

| Library | Inbox: OCR drafts | PDF import |
| :---: | :---: | :---: |
| <img src="docs/phase4/screenshots/library.png" width="200"><br>Courses, exam countdown, mastery | <img src="docs/phase4/screenshots/inbox-ocr-drafts.png" width="200"><br>Drafts tagged by source | <img src="docs/phase4/screenshots/pdf-import-drafts.png" width="200"><br>Drafts with page numbers |

| Save selected | Review: answer and ratings | Review summary |
| :---: | :---: | :---: |
| <img src="docs/phase4/screenshots/save-selected.png" width="200"><br>Choose a deck | <img src="docs/phase4/screenshots/review-answer.png" width="200"><br>Next interval per rating | <img src="docs/phase4/screenshots/review-summary.png" width="200"><br>Count, time, pace, next due |

| Quiz | Stats after a review | Study reminder |
| :---: | :---: | :---: |
| <img src="docs/phase4/screenshots/quiz.png" width="200"><br>Built from stored cards | <img src="docs/phase4/screenshots/stats.png" width="200"><br>Streak and mastery | <img src="docs/phase4/screenshots/study-reminder.png" width="200"><br>Daily reminder |

## Run it

Requires Flutter 3.47.8 (Dart 3.13.7) and an Android phone or emulator (minSdk 24).

```bash
git clone https://github.com/JASSIM-ALHUMAID/MindStack
cd MindStack
git checkout final-submission
flutter pub get
flutter run
```

- Generated drift code is committed, so no build step is needed. After changing a table, run `dart run build_runner build --delete-conflicting-outputs` and commit the result.
- There are no environment variables, API keys, service-account files or Firebase config. Nothing secret is committed.
- Release build: `flutter build apk --release`. Signing uses an untracked `android/key.properties` (template: `android/key.properties.example`); without it the build falls back to the debug key, which is what the submitted APK uses. R8 shrinking is off: with it on, ML Kit's recogniser classes were removed and image OCR failed. Details in [docs/phase4/release.md](docs/phase4/release.md).
- `compileSdk` 37 and core library desugaring are already set in `android/app/build.gradle.kts`; Gradle installs platform 37 on the first build.
- Fonts load at start-up, so after pulling changes do a full restart, not a hot reload.

## Test it

```bash
flutter analyze
flutter test
flutter test integration_test/main_flow_test.dart   # needs a connected Android device or emulator
```

On Windows, `flutter test` also needs Visual Studio's C++ build tools for the PDFium build hook. The integration test drives the real app: import a shared deck, edit the draft, save it, study and rate it, then check Stats.

CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)) runs on every pull request and push to `main`: `flutter analyze` and the tests with coverage, then the main-flow test on an Android 14 emulator, a release APK build and an install check. [docs/phase4/testing.md](docs/phase4/testing.md) lists the test files.

Manual main flow, checked on the release APK on 8 December 2026:

1. Open on a clean install. Library shows the seeded sample library.
2. Inbox, Screenshots or PDF, choose a file. A progress row appears, then placeholder drafts.
3. Cancel, then Keep. The drafts found so far stay, tagged SLIDE, PHOTO or PDF.
4. Edit a draft, untick one, Save selected, choose a deck. The drafts leave the Inbox and a snackbar confirms the count.
5. Open Library and the deck. Card count and mastery show the new values with no refresh.
6. Study, flip the card, rate Again, Hard, Good or Easy. The next card appears, then the summary.
7. Quiz. Answer the questions and check score, accuracy and missed cards.
8. Stats. The streak shows the new day and the rated card appears under Weakest cards.

Fixtures for a phone:

```bash
adb push test/fixtures/mindstack/valid/ /sdcard/Download/
adb push test/fixtures/pdf/mindstack-ocr-sample.pdf /sdcard/Download/
```

Verification on commit `fd317e0`: `flutter analyze` reports no issues, `dart format` was applied, 593 tests pass, a fresh clone builds with `flutter pub get`, and the manual flow above passed on the release build.

## Data, state and persistence

All data is local. Drift on SQLite is the single source of truth; schema v3 has six tables (Courses, Decks, Flashcards, DraftCards, ReviewLogs, Meta). The rules live in the store: foreign keys with `ON DELETE CASCADE`, CHECK constraints on non-blank text and valid schedule ranges, one deck title per course (case-insensitive), enums stored by name, and indexes on the lookup columns.

The four repository interfaces in `domain/repositories.dart` are implemented in `data/`. `DriftTransactionRunner` makes saving drafts, merging decks and rating a card atomic. Repositories throw only typed failures (NotFound, Conflict, InvalidInput, StorageFailure) with a plain message; detail goes to `AppLogger`. Migrations v1 to v3 are tested, the sample library is seeded once (guarded by a flag in Meta), and settings use shared_preferences. There is no account, server or network call.

flutter_riverpod is the only shared-state package. Screens never keep their own copy of a database row.

| Kind of state | Where it lives |
| --- | --- |
| Courses, decks, cards, drafts, review logs | StreamProviders over live Drift queries |
| Writes to that data | Command classes: LibraryCommands, CardCommands, InboxCommands, ReminderCommands |
| Selected tab, review session, quiz session, import state | Riverpod notifiers and providers |
| Streak, weakest cards, mastery by deck, Inbox progress | Derived providers, never stored |
| Settings | `settingsProvider` saved with shared_preferences |
| Card flip, form text, planner inputs | `setState` and `Form` |

**Shared-state proof:** save drafts in the Inbox, then with no refresh the Inbox clears them, Library and Deck Editor show the new cards, Review queues them, Quiz has enough cards, and Stats counts their mastery and, after a rating, the streak and weakest card. [test/application/shared_state_test.dart](test/application/shared_state_test.dart) covers this at provider level, including a write that bypasses the commands, and [test/presentation/shared_state_flow_test.dart](test/presentation/shared_state_flow_test.dart) covers it through every tab.

## Errors and expected states

Every essential flow has loading, empty, success and failure states. Forms validate before writing and keep the text in the open sheet on failure. Errors show a plain message with Retry or a specific action; the raw error only goes to the log. A failed share offers Retry, a full disk is named, a deleted deck shows not-found, a failed startup offers Retry, and a global handler covers uncaught errors. The app's own manifest asks for no internet permission, and `test/offline_test.dart` fails if it gains one (the built APK still lists INTERNET from ML Kit's libraries; the app makes no network call). See the [failure matrix](docs/phase4/failure-matrix.md).

Every main screen lays out without overflow at 320×568, 412×915 and 800×1280, both orientations, at 1x and 2x text. Touch targets are at least 48 dp, icon-only buttons have labels, contrast is 4.5:1 or more, and right-to-left content is isolated. See the [accessibility notes](docs/phase4/accessibility.md).

## Project structure

Layers import downwards only: `core` → `domain` → `data` → `application` → `presentation`, so `domain` has no Flutter dependency.

```text
lib/
  main.dart, app.dart, router.dart, theme/
  core/          clock, ids, logger, date helpers (no app imports)
  domain/        enums, failures, SM-2 scheduler, quiz builder, streak, .mindstack format, contracts, models/
  data/          drift database (v3), repositories, mappers, failure mapping, ML Kit and pdfrx adapters, pickers, notifications, seed
  application/   providers, command classes, import notifiers, review, quiz, stats, reminders, startup
  presentation/  screens/ and widgets/ (Material 3 only)
test/            domain, data, application, presentation, core; support/; fixtures/
integration_test/ main_flow_test.dart
assets/fonts/    Newsreader, Inter, JetBrains Mono + OFL licences
```

## Packages

| Package | Purpose | License | Status |
| --- | --- | --- | --- |
| Flutter SDK and Material 3 widgets | App framework and UI components | BSD-3-Clause | In use |
| flutter_riverpod | Shared state management (the only third-party state package) | MIT | In use |
| go_router | Navigation and routes | BSD-3-Clause | In use |
| fl_chart | Progress charts (mastery by deck) | MIT | In use |
| lucide_icons_flutter | Lucide icons, the same set as the Figma file | MIT | In use |
| drift | Type-safe SQLite database | MIT | In use |
| drift_flutter | Opens the drift database on Android, iOS and desktop | MIT | In use |
| path_provider | Finds the app's storage folder for the database file | BSD-3-Clause | In use |
| sqlite3 | Reads SQLite error codes to show clear save errors | MIT | In use |
| uuid | Generates unique ids | MIT | In use |
| shared_preferences | Saves TTS and reminder settings | BSD-3-Clause | In use |
| file_picker | Picks `.mindstack` files to import | MIT | In use |
| share_plus | Opens the platform share sheet for `.mindstack` exports | BSD-3-Clause | In use |
| flutter_tts | Reads review questions and answers aloud on request | MIT | In use |
| google_mlkit_text_recognition | On-device English text recognition (OCR) | MIT | In use |
| image_picker | Picks gallery screenshots and camera photos for OCR | BSD-3-Clause | In use |
| url_launcher | Opens the app's settings page after a permission refusal | BSD-3-Clause | In use |
| pdfrx | Reads lecture PDFs: page text, and page images for OCR | MIT | In use |
| flutter_local_notifications | Schedules the daily study reminder on the device | BSD-3-Clause | In use |
| timezone | Keeps the reminder at the same local time across time zones and daylight saving | BSD-2-Clause | In use |
| flutter_timezone | Reads the phone's time zone name for the reminder | Apache-2.0 | In use |
| flutter_lints | Lint rules | BSD-3-Clause | In use (dev) |
| drift_dev | Generates the drift database code | MIT | In use (dev) |
| build_runner | Runs the code generators | BSD-3-Clause | In use (dev) |

ML Kit runs on the device and reads Latin script only, so English notes and slides work, and Arabic text is displayed but not recognised.

## Fonts, icons and assets

| Font | Used for | License |
| --- | --- | --- |
| Newsreader SemiBold | Screen and card titles | SIL Open Font License 1.1 |
| JetBrains Mono | Small uppercase labels and pills | SIL Open Font License 1.1 |
| Inter (Regular, Medium) | Body text and buttons | SIL Open Font License 1.1 |

The files in `assets/fonts/` are static weights cut from the Google Fonts variable fonts, with each licence next to it (`OFL-*.txt`). Icons are Lucide (lucide.dev, ISC) through `lucide_icons_flutter` (MIT). The sample data in `lib/data/sample_data.dart` and the test fixtures were written by the group; no external dataset, stock image or third-party code is included.

Design: https://www.figma.com/design/KAn2gOCkXUHv5M9FcC4rlW/SWE463?node-id=0-1&p=f&t=ej3erY94YMC1eWmT-0

## Known limitations

- OCR reads Latin script only, so Arabic cards have to be typed by hand.
- PDF import reads up to 100 pages and 50 MB. Password-protected PDFs are refused.
- The study reminder uses inexact Android alarms, so it can arrive a few minutes late. Some phone makers stop alarms for apps that are not exempt from battery optimisation.
- Discard these covers only the latest import and is forgotten after a restart. Camera photos can include text from other apps.
- The share sheet is platform-owned; the `.mindstack` export is covered by parser and encoder tests, and the sheet was checked by hand on Android.
- Verified on one Android phone. Every main screen is laid out in tests at three sizes, but no tablet, iOS or web build has been checked by hand.
- The application id is still `com.example.mindstack`. Changing it would orphan the database on phones that already have the app.

## Team and contributions

SWE 463, Group 03.

| Member | Main work in Phase 4 | Evidence |
| --- | --- | --- |
| Firas Almashama (202263160) | Study reminders; Inbox OCR experience (progress, cancel, keep or discard, batch discard with Undo); shared-state proof and tests | PR #44, #45, #46; issues #24, #25, #30 |
| Jassim Alhumaid (202257400) | Architecture and drift schema; OCR contract, ML Kit adapter and card segmenter; image import; code hygiene and toolchain pin | PR #12, #13, #35, #36, #38, #41; issues #1, #2, #20, #21, #22 |
| Muhannad AlMelaifi (202253960) | PDF import and import quality; review sessions and timing; TTS and settings; `.mindstack` import; Arabic RTL | PR #14, #15, #18, #37, #39, #40, #43, #47; issues #3, #5, #8, #23, #26, #27, #28, #42 |
| Ibrahim Almuhanna (202178330) | Failure handling and failure matrix; responsive layout, contrast and TalkBack fixes; tests and CI; release build and welcome tour | PR #48, #49; issues #29, #31, #32, #33, #34 |

Every change went through a pull request reviewed by another member. Branches are `feat/<task>`; commit messages are `feat(scope):`, `fix(scope):`, `docs:` or `test:`. The Phase 3 PRs that built the base are listed in the final report.

Repository: https://github.com/JASSIM-ALHUMAID/MindStack · [pull requests](https://github.com/JASSIM-ALHUMAID/MindStack/pulls) · [issues](https://github.com/JASSIM-ALHUMAID/MindStack/issues)

## AI use disclosure

Claude (Anthropic) was used in this project. The permitted use was design and architecture feedback and help with the automated tests. The team reviewed the submitted code, ran the analyzer, tests and release build, and each member can explain their own code, the architecture, the data and state flow, and one technical decision.

## More documentation

- [Failure matrix](docs/phase4/failure-matrix.md), [accessibility notes](docs/phase4/accessibility.md), [test files](docs/phase4/testing.md), [release build](docs/phase4/release.md), [welcome tour](docs/phase4/welcome-tour.md)
- Phase 3 [plan](docs/plan/phase3-plan.md) and [material](docs/phase3/); sample [`.mindstack`](test/fixtures/mindstack/README.md) and [PDF](test/fixtures/pdf) fixtures
