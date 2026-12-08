# Automated tests (P4-13)

## How to run

| What | Command | Where |
|---|---|---|
| Static analysis | `flutter analyze` | Any machine with Flutter 3.47.8 |
| Unit and widget tests | `flutter test` | Any machine with Flutter 3.47.8 (Windows also needs Visual Studio's C++ tools for the PDFium build hook) |
| Main-flow integration test | `flutter test integration_test/main_flow_test.dart` | With an Android emulator or phone connected |

GitHub Actions ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)) runs all three on every pull request and every push to `main`:

- **Analyze and unit/widget tests** (Ubuntu): `flutter analyze`, then `flutter test --coverage`. The JSON test report and `lcov.info` are uploaded as the `test-results` artifact.
- **Main flow on an Android emulator** (API 34): runs the integration test.

## Main-flow integration test

[integration_test/main_flow_test.dart](../../integration_test/main_flow_test.dart) drives the real app on a device: **import** a shared deck in the Inbox → **edit** the draft's question → **save** it into a deck (Library shows 1 card) → **study** it in Review and reveal the answer → **rate** it Good → **Stats** shows a one-day streak. Only the system file picker (it returns a deck held in memory) and the database (in memory, so the phone's data is untouched) are replaced.

## Gaps filled in Phase 4

| Area named in the issue | Tests |
|---|---|
| Card segmenter | `test/domain/card_segmenter_test.dart` (56 tests) |
| Recogniser failures | `test/data/mlkit_text_recognizer_test.dart` (new): no text, missing file, undecodable image, engine error, no native plugin, closing the engine; plus `test/domain/text_recognizer_test.dart` and `test/application/ocr_test.dart` |
| Reminder scheduler | `test/domain/reminder_scheduler_test.dart` (next reminder time), `test/application/reminders_test.dart`, `test/presentation/reminder_sheet_test.dart`, `test/presentation/reminder_tap_test.dart` |
| Migration | `test/data/migration_test.dart`, `test/data/schema_test.dart` |
| Failure matrix | `test/presentation/failure_matrix_test.dart`, `test/core/error_handling_test.dart`, `test/offline_test.dart` (see [failure-matrix.md](failure-matrix.md)) |
| Input validation | `test/application/validation_test.dart` (new) |

Not covered by automated tests, checked by hand on a phone: the thin plugin adapters (`platform_*_picker.dart`, `platform_deck_sharer.dart`, `platform_app_settings.dart`, `local_notification_reminder_scheduler.dart`), which only pass calls to Android, and real camera, gallery and notification delivery.

## Test files

### test/domain

| File | Tests |
|---|---|
| `card_segmenter_test.dart` | 56 |
| `choices_test.dart` | 10 |
| `failures_test.dart` | 5 |
| `image_picker_test.dart` | 3 |
| `mindstack_file_test.dart` | 9 |
| `models_test.dart` | 7 |
| `pdf_pages_test.dart` | 18 |
| `quiz_builder_test.dart` | 8 |
| `reminder_scheduler_test.dart` | 5 |
| `scheduler_test.dart` | 8 |
| `streak_test.dart` | 9 |
| `text_recognizer_test.dart` | 2 |

### test/data

| File | Tests |
|---|---|
| `card_repository_test.dart` | 16 |
| `draft_repository_test.dart` | 13 |
| `failure_mapping_test.dart` | 15 |
| `library_repository_test.dart` | 10 |
| `migration_test.dart` | 4 |
| `mlkit_text_recognizer_test.dart` | 8 |
| `pdfrx_pdf_reader_test.dart` | 5 |
| `review_log_repository_test.dart` | 5 |
| `schema_test.dart` | 11 |
| `seed_test.dart` | 4 |

### test/application

| File | Tests |
|---|---|
| `card_commands_test.dart` | 13 |
| `deck_import_test.dart` | 10 |
| `image_import_test.dart` | 17 |
| `import_activity_test.dart` | 3 |
| `import_batch_test.dart` | 6 |
| `inbox_commands_test.dart` | 18 |
| `library_commands_test.dart` | 11 |
| `ocr_test.dart` | 6 |
| `pdf_import_test.dart` | 21 |
| `quiz_test.dart` | 8 |
| `rating_log_test.dart` | 5 |
| `reminders_test.dart` | 12 |
| `review_sessions_test.dart` | 10 |
| `review_summary_test.dart` | 6 |
| `review_test.dart` | 17 |
| `settings_test.dart` | 10 |
| `shared_state_test.dart` | 3 |
| `startup_test.dart` | 4 |
| `stats_test.dart` | 4 |
| `validation_test.dart` | 2 |

### test/core

| File | Tests |
|---|---|
| `error_handling_test.dart` | 8 |

### test/presentation

| File | Tests |
|---|---|
| `accessibility_test.dart` | 5 |
| `add_card_sheet_test.dart` | 3 |
| `app_gate_test.dart` | 1 |
| `app_smoke_test.dart` | 1 |
| `async_value_view_test.dart` | 2 |
| `content_text_test.dart` | 8 |
| `create_deck_sheet_test.dart` | 1 |
| `deck_editor_test.dart` | 6 |
| `failure_matrix_test.dart` | 12 |
| `import_quality_test.dart` | 13 |
| `inbox_screen_test.dart` | 29 |
| `quiz_screen_test.dart` | 3 |
| `reminder_sheet_test.dart` | 8 |
| `reminder_tap_test.dart` | 4 |
| `responsive_test.dart` | 4 |
| `review_navigation_test.dart` | 2 |
| `review_screen_test.dart` | 6 |
| `review_summary_test.dart` | 4 |
| `save_feedback_test.dart` | 3 |
| `shared_state_flow_test.dart` | 1 |
| `stats_screen_test.dart` | 3 |

### Other

| File | Tests |
|---|---|
| `test/offline_test.dart` | 3 |
| `integration_test/main_flow_test.dart` | 1 |

**66 files, 548 test declarations.** Some declarations run in a loop (for example every screen at 3 sizes × 2 orientations × 2 text scales, or every colour pair), so the number of tests run is higher; the CI report gives the exact count.

## Results

Fill in from the latest green CI run (Actions → CI → the run → `test-results` artifact):

| Job | Result | Tests passed | Date / commit |
|---|---|---|---|
| Analyze | | n/a | |
| Unit and widget tests | | | |
| Main flow (emulator) | | 1 | |
