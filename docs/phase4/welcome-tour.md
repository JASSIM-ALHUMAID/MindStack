# Welcome tour (P4-15, optional)

An optional extra, not part of the approved Phase 2 scope.

## What it does

- **When:** on the first launch, once the app has opened its data, a full-screen tour opens over Library.
- **Steps:** five, one per tab in bottom-bar order: Inbox, Library, Review, Quiz, Stats. Each shows the tab's icon, its name and one or two sentences on what it is for.
- **Controls:** **Skip** on every step, **Back** from the second step, **Next**, and **Start studying** on the last step. Android's back button closes it too.
- **Seen flag:** however it is closed, `tourSeen` is saved in shared_preferences (through `SettingsNotifier.setTourSeen`), so later launches go straight to Library. If saving fails the error is logged and the tour simply shows again next time.
- **Replay:** the compass button (**Welcome tour**) in the Library header.
- **Large text:** each step scrolls when it does not fit, so it works at double text size on a small phone.

Code: `lib/presentation/widgets/welcome_tour.dart`. Tests: `test/presentation/welcome_tour_test.dart` (shown on the first launch, every step, Back, Skip from any step, saved flag, not shown again, replay, double text on a small phone). The main-flow integration test skips the tour on a fresh emulator.

## Differences from the Phase 2 design (for the final comparison)

- The tour itself is new; Phase 2 had no onboarding.
- The issue asked for replay from Settings. MindStack has no Settings screen (its settings, TTS and the reminder, sit in the Review header), so the replay button is in the Library header, the screen the app opens on.
- The optional "load or clear the sample data" step was left out: the sample data is already loaded on the first launch.
