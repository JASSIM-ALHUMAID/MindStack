import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/quiz.dart';
import '../../application/review.dart';
import '../../application/tab.dart';
import '../widgets/reminder_tap_listener.dart';
import 'inbox_screen.dart';
import 'library_screen.dart';
import 'quiz_screen.dart';
import 'review_screen.dart';
import 'stats_screen.dart';

/// Largest text scale for the bottom navigation labels.
const double kNavLabelMaxTextScale = 1.5;

/// Hosts the five main tabs behind a Material 3 NavigationBar.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const List<Widget> _pages = [
    InboxScreen(),
    LibraryScreen(),
    ReviewScreen(),
    QuizScreen(),
    StatsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(tabIndexProvider);
    return PopScope(
      // Library is the start tab. Back from any other tab returns to Library first.
      canPop: index == 1,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) ref.read(tabIndexProvider.notifier).set(1);
      },
      child: Scaffold(
        // Reschedules the study reminder and opens Review when it is tapped.
        body: ReminderTapListener(
          child: SafeArea(
            child: IndexedStack(index: index, children: _pages),
          ),
        ),
        // The bar has a fixed height, so its short labels stop growing at
        // 1.5x; all other text follows the user's full text size.
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: kNavLabelMaxTextScale,
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) {
              // Only a manual entry into Review starts the general due queue.
              // Study/Drill start their own session before switching tabs, so
              // those programmatic switches must not replace their selection.
              if (i == 2 && index != 2) {
                unawaited(ref.read(reviewProvider.notifier).start());
              }
              // A quiz in progress is kept; otherwise it is rebuilt so cards
              // added or deleted since it was built are used.
              if (i == 3 && index != 3) {
                ref.read(quizProvider.notifier).refreshIfIdle();
              }
              ref.read(tabIndexProvider.notifier).set(i);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(LucideIcons.inbox),
                label: 'INBOX',
              ),
              NavigationDestination(
                icon: Icon(LucideIcons.book),
                label: 'LIBRARY',
              ),
              NavigationDestination(
                icon: Icon(LucideIcons.bookOpen),
                label: 'REVIEW',
              ),
              NavigationDestination(
                icon: Icon(LucideIcons.circleQuestionMark),
                label: 'QUIZ',
              ),
              NavigationDestination(
                icon: Icon(LucideIcons.chartNoAxesColumn),
                label: 'STATS',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
