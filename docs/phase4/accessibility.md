# Responsive layout and accessibility (P4-12)

## Target sizes

| Name | Logical size (portrait) | Example device |
|---|---|---|
| Small phone | 320 × 568 | iPhone SE (1st gen), small Android phones |
| Large phone | 412 × 915 | Pixel 7 class |
| Tablet | 800 × 1280 | 10-inch Android tablet |

Each size is checked in portrait and landscape, at text scale 1.0 and 2.0: 12 combinations, each visiting every main screen and scrolling it to the end. A layout overflow anywhere fails the test ([test/presentation/responsive_test.dart](../../test/presentation/responsive_test.dart)).

## Per-screen checklist

| Screen | No overflow (3 sizes × 2 orientations × 1.0 / 2.0) | Touch targets ≥ 48 dp | Screen reader | Notes |
|---|---|---|---|---|
| Inbox | `responsive_test` | `responsive_test` › tap targets | Icon buttons have tooltips; drafts can be deleted with the **Delete draft** action (no swipe needed) | "Swipe left to delete" hint may wrap at large text |
| Library | `responsive_test` | `responsive_test` › tap targets | Deck rows read title and card count | Mastery % widens instead of wrapping |
| Deck Editor | `responsive_test` | `responsive_test` › tap targets | Back and More actions have tooltips | App bar grows with the text; long titles end in "…" there (read in full by screen readers) |
| Review | `responsive_test` (with the answer and ratings shown) | `responsive_test`, `accessibility_test` | Card is a button with the hint "Shows the answer" / "Hides the answer"; each rating reads e.g. "Good, next review in 3d" | Rating buttons are two equal-height rows that grow with the text |
| Quiz | `responsive_test` | `responsive_test` › tap targets | Options are buttons; after answering, the chosen one reads "Correct answer" or "Wrong answer" (the icons are visual only) | Letter circles grow with the text |
| Stats | `responsive_test` | `responsive_test` › tap targets | Each day in the streak grid reads its date and whether you studied | Chart labels are cut to two lines |
| Bottom sheets | Scroll when taller than the screen | Material buttons | Form fields have labels | Before this change, a tall sheet at large text overflowed instead of scrolling |
| Bottom navigation | `responsive_test` | M3 NavigationBar | Labels on every tab | Material's NavigationBar caps its labels at 1.3× so they fit its fixed height; everything else follows the full text size |

At text scale 1.5 and above, the actions in a screen header (for example **+ Course**) go under the title, so the title keeps the full width.

## Contrast

Every text colour pair passes 4.5:1 (WCAG AA for small text), checked in [test/presentation/accessibility_test.dart](../../test/presentation/accessibility_test.dart).

| Pair | Before | After |
|---|---|---|
| "DAYS TO EXAM" pill (recorded in Phase 2) | ≈ 2.7:1 | 5.5:1 (fixed in Phase 3 with `primaryInk`) |
| Inactive bottom-nav labels (recorded in Phase 2) | ≈ 4.1:1 | 5.8:1 (fixed in Phase 3 with `navInactive`) |
| "ANSWER", "WHY", "PLAN" labels (`muted` on `tint`) | 4.0:1 | 4.7:1 |
| Hard rating text (`hard` on card) | 3.8:1 | 5.8:1 |
| Good rating text (`success` on card) | 4.1:1 | 5.7:1 |
| Correct quiz option (white on `success`) | 4.1:1 | 5.8:1 |
| "Mastered" pill | 3.5:1 | 4.9:1 |

`muted`, `success` and `hard` were darkened slightly from the Figma values; the hue is unchanged. This is a difference from the Phase 2 design to note in the final comparison.

## How to check by hand

On an Android phone: Settings → Display → Font size and Display size at the largest, then turn on TalkBack and go through each screen. On an Inbox draft, the TalkBack actions menu offers **Delete draft**.
