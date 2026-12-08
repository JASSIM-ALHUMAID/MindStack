# Failure matrix (P4-10)

Every essential flow fails gracefully: the user sees a plain message (never the raw error) and, where trying again can help, a way to do so. The full error and stack trace go to the log through `AppLogger`.

## Global safety net

Errors that no flow catches are handled in [lib/core/error_handling.dart](../../lib/core/error_handling.dart), installed in `main()` before `runApp`:

| Hook | What happens |
|---|---|
| `FlutterError.onError` | Logs the error with its stack. Errors from a callback (for example a button) also show the SnackBar "Something went wrong. Please try again." Errors that `AppLogger` already reported, and layout warnings, are logged only. |
| `PlatformDispatcher.onError` | Logs an async error nothing awaited, shows the same SnackBar, and marks it handled so the app keeps running. |
| `ErrorWidget.builder` | A widget that fails to build is replaced by "This part of the screen couldn't be shown." instead of the red error screen. |

A burst of errors (for example one per frame) shows a single SnackBar. Tests: [test/core/error_handling_test.dart](../../test/core/error_handling_test.dart).

## Matrix

| Flow | Failure | User sees | Recovery | Test |
|---|---|---|---|---|
| Startup | Database cannot open | "MindStack couldn't open your data." | Retry | `app_gate_test.dart` |
| Startup | Disk full | Same title, plus "Your phone is out of storage. Free up some space and try again." | Retry | `failure_matrix_test.dart` › Storage full |
| Any screen | Database read error | "Couldn't load this. Please try again." in place of the content | Leave and reopen the screen | `async_value_view_test.dart`, `deck_editor_test.dart` |
| Any save | Database write error | SnackBar "Couldn't save. Please try again." | Repeat the action | `save_feedback_test.dart`, `reminder_sheet_test.dart` |
| Any save | Disk full | SnackBar with the out-of-storage message | Free space, repeat | `failure_mapping_test.dart` › out of storage |
| Image import | Gallery or camera permission denied | "Photo access was denied…" | Try again; Open settings after a second refusal | `inbox_screen_test.dart` › a denial…, a second denial… |
| Image import | Picker crashed | "Couldn't import these images. Please try again." | Try again | `failure_matrix_test.dart` › Import read error |
| Image import | Unreadable image | "This image couldn't be opened. Try another one." | Choose other images / Take another picture | `failure_matrix_test.dart` › Import read error, `text_recognizer_test.dart` |
| Image import | No text or no cards | "No text was found in this image." / "No cards were found in this image." | Choose other images | `inbox_screen_test.dart` › no text…, no cards found… |
| Image import | OCR engine missing | "Text recognition is not available on this device." | Choose other images | `failure_matrix_test.dart` › OCR engine missing |
| Image import | Drafts cannot be saved (disk full) | Out-of-storage message | Choose other images | `failure_matrix_test.dart` › Storage full |
| PDF import | Picker crashed | "Couldn't import this PDF. Please try again." | Retry import (opens the picker) | `failure_matrix_test.dart` › Import read error |
| PDF import | Damaged, password-protected, over 50 MB or over 100 pages | A message naming the reason | Choose another file (no Retry: the same file would fail) | `pdf_import_test.dart`, `inbox_screen_test.dart` › a refused PDF… |
| PDF import | Some pages unreadable | Imports the rest and says how many pages failed | n/a | `inbox_screen_test.dart` › a partly unreadable PDF… |
| PDF import | Every page unreadable / OCR missing | "This PDF's pages couldn't be read." / OCR message | Choose another file | `pdf_import_test.dart` › every page failing… |
| PDF import | Unexpected error | "Couldn't import this PDF. Please try again." | Retry import (same file) | `inbox_screen_test.dart` › an unexpected PDF error… |
| Deck file import | Picker crashed | "Couldn't open the file picker." | Retry import (opens the picker) | `failure_matrix_test.dart` › Import read error |
| Deck file import | Not a deck, too large, bad JSON | A message naming the reason | Choose another file (no Retry) | `deck_import_test.dart`, `failure_matrix_test.dart` |
| Deck file import | File read error | "Couldn't read the file. Try again." | Retry import | `deck_import_test.dart` |
| Deck file import | Disk full | Out-of-storage message | Retry import | `failure_matrix_test.dart` › Storage full |
| Share deck | Share sheet or file write failed | SnackBar "Couldn't share this deck. Please try again." | Retry in the SnackBar | `failure_matrix_test.dart` › Share failure, `deck_editor_test.dart` |
| Share deck | Disk full | Out-of-storage message | Retry in the SnackBar | `failure_matrix_test.dart` › Share failure |
| Reminder | Notification permission refused | The sheet explains and the reminder stays off | Open settings | `reminder_sheet_test.dart` › a refused permission… |
| Reminder | Settings page will not open | Says where to find the setting | n/a | `reminder_sheet_test.dart` |
| Reminder | Permission request or scheduling crashed | "Couldn't save. Please try again." and the switch stays off | Toggle again | `failure_matrix_test.dart` › Permission denied, `reminder_sheet_test.dart` |

Test files are under `test/`; `›` points to the group or test name.

## Offline

MindStack makes no network calls, so there is no network-error state (as approved in Phase 2):

- The app's own manifest (`android/app/src/main/AndroidManifest.xml`) asks for no `INTERNET` permission. The built release APK still lists `INTERNET` and `ACCESS_NETWORK_STATE`: Android merges them in from the plugins' libraries (most likely ML Kit's Google Play services dependencies, which use them for their own usage logging). MindStack's code never uses them, and OCR works without a connection. CI prints the APK's permissions on every run.
- No app code uses an HTTP client, socket or network image, and no network package is a direct dependency. `http` is pulled in only by `timezone`, which the app loads from its bundled data (`latest_all.dart`).
- OCR (ML Kit Latin model), PDF reading (PDFium), the database, preferences and notifications all run on the phone.

[test/offline_test.dart](../../test/offline_test.dart) fails if the app's own manifest gains `INTERNET` or the code gains a network API.
