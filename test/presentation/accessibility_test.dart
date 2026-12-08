// P4-12: text contrast of the palette and what screen readers announce.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/cards.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/library.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/presentation/screens/inbox_screen.dart';
import 'package:mindstack/presentation/screens/review_screen.dart';
import 'package:mindstack/theme/app_theme.dart';

import '../support/container.dart';
import '../support/pump.dart';

/// WCAG 2.x contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// [color] at the 12 % opacity [PillLabel] uses, over [surface].
Color pillFill(Color color, Color surface) =>
    Color.alphaBlend(color.withValues(alpha: 0.12), surface);

void main() {
  group('text contrast is at least 4.5:1 (WCAG AA, small text)', () {
    const white = Colors.white;
    final pairs = <String, (Color, Color)>{
      'muted on background': (AppColors.muted, AppColors.background),
      'muted on card': (AppColors.muted, AppColors.card),
      // "ANSWER", "WHY" and "PLAN" labels on the tinted cards
      'muted on tint': (AppColors.muted, AppColors.tint),
      'muted on chip': (AppColors.muted, AppColors.chip),
      'ink on tint': (AppColors.ink, AppColors.tint),
      'primary on card': (AppColors.primary, AppColors.card),
      'primary on background': (AppColors.primary, AppColors.background),
      'white on primary (buttons)': (white, AppColors.primary),
      'white on danger': (white, AppColors.danger),
      // Quiz: the correct option is white text on green
      'white on success': (white, AppColors.success),
      'white on hard': (white, AppColors.hard),
      // Review rating buttons: coloured text on the card
      'danger on card (Again)': (AppColors.danger, AppColors.card),
      'hard on card (Hard)': (AppColors.hard, AppColors.card),
      'success on card (Good)': (AppColors.success, AppColors.card),
      // Bottom navigation (recorded as failing in Phase 2)
      'inactive nav label on bar': (AppColors.navInactive, AppColors.card),
      // "DAYS TO EXAM" pill (recorded as failing in Phase 2)
      'exam pill on card': (
        AppColors.primaryInk,
        pillFill(AppColors.primary, AppColors.card),
      ),
      'exam pill on background': (
        AppColors.primaryInk,
        pillFill(AppColors.primary, AppColors.background),
      ),
      'Mastered pill': (
        AppColors.success,
        pillFill(AppColors.success, AppColors.card),
      ),
      'danger pill': (
        AppColors.danger,
        pillFill(AppColors.danger, AppColors.card),
      ),
      'hard pill': (AppColors.hard, pillFill(AppColors.hard, AppColors.card)),
    };
    for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
      test(name, () {
        expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('Review', () {
    Future<void> pumpReview(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = makeContainer();
      await container.read(appStartupProvider.future);
      final db = container.read(databaseProvider);
      await db.delete(db.flashcards).go();
      final library = container.read(libraryCommandsProvider);
      final course = await library.createCourse(
        title: 'Course',
        examDate: DateTime(2026, 12, 1),
      );
      final deckId = await library.createDeck(courseId: course, title: 'Deck');
      await container
          .read(cardCommandsProvider)
          .addCard(deckId: deckId, question: 'What is DNA?', answer: 'Genes');
      await pumpInApp(tester, container, const ReviewScreen());
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    testWidgets('the card is a button whose hint says what a tap does', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpReview(tester);

      expect(
        tester.getSemantics(find.text('What is DNA?')),
        isSemantics(isButton: true, hint: 'Shows the answer'),
      );

      await tester.tap(find.text('What is DNA?'));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('What is DNA?')).hint,
        'Hides the answer',
      );
      semantics.dispose();
    });

    testWidgets('each rating is one button that names its next review', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpReview(tester);
      await tester.tap(find.text('What is DNA?'));
      await tester.pumpAndSettle();

      for (final label in ['Again', 'Hard', 'Good', 'Easy']) {
        expect(
          find.bySemanticsLabel(RegExp('^$label, next review in .+')),
          findsOneWidget,
          reason: label,
        );
      }
      semantics.dispose();
    });

    testWidgets('rating buttons are at least 48 dp tall and keep one height '
        'per row at double text size', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpReview(tester);
      await tester.tap(find.text('What is DNA?'));
      await tester.pumpAndSettle();

      Rect button(String label) => tester.getRect(
        find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first,
      );
      expect(button('Again').height, greaterThanOrEqualTo(48));
      expect(button('Again').height, button('Hard').height);
      expect(button('Good').height, button('Easy').height);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a draft can be deleted without swiping, through a screen '
      'reader action, and Undo is offered', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = makeContainer();
    await container.read(appStartupProvider.future);
    await pumpInApp(tester, container, const InboxScreen());
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final tiles = find.byType(Dismissible);
    final before = tiles.evaluate().length;
    final deleted = tester.widget<Dismissible>(tiles.first).key!;
    expect(before, greaterThan(0), reason: 'the sample data has drafts');

    final node = tester.getSemantics(tiles.first);
    const delete = CustomSemanticsAction(label: 'Delete draft');
    expect(
      node.getSemanticsData().customSemanticsActionIds,
      contains(CustomSemanticsAction.getIdentifier(delete)),
    );
    // The view's own semantics owner, as TalkBack would reach it.
    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(delete),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }

    // The Undo SnackBar is a Dismissible too, so check the draft itself.
    expect(find.byKey(deleted), findsNothing);
    expect(find.text('Draft deleted'), findsOneWidget);
    semantics.dispose();
  });
}
