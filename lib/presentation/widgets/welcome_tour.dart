import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/services.dart';
import '../../application/settings.dart';
import '../../theme/app_theme.dart';

/// One page of the welcome tour.
@immutable
class TourStep {
  const TourStep({required this.icon, required this.title, required this.text});

  /// The same icon as the tab in the bottom bar.
  final IconData icon;
  final String title;
  final String text;
}

/// The tour: one step per tab, in the order of the bottom bar.
const List<TourStep> kTourSteps = [
  TourStep(
    icon: LucideIcons.inbox,
    title: 'Inbox',
    text:
        'Turn screenshots, photos of slides, lecture PDFs or a deck from a '
        'classmate into draft cards. Check and edit them, then save them to a '
        'deck.',
  ),
  TourStep(
    icon: LucideIcons.book,
    title: 'Library',
    text:
        'Your courses and decks, with the days left to each exam and how '
        'much of each deck you already know.',
  ),
  TourStep(
    icon: LucideIcons.bookOpen,
    title: 'Review',
    text:
        'Study the cards that are due. Tap a card to see the answer, then say '
        'how well you knew it; MindStack picks when you see it again.',
  ),
  TourStep(
    icon: LucideIcons.circleQuestionMark,
    title: 'Quiz',
    text:
        'Test yourself with multiple-choice questions made from your cards. '
        'Cards you get wrong come back in your next review.',
  ),
  TourStep(
    icon: LucideIcons.chartNoAxesColumn,
    title: 'Stats',
    text:
        'Your study streak, how well you know each deck, your weakest cards, '
        'and a plan to cover every card before the exam.',
  ),
];

/// Shows the welcome tour over the app, then saves that it was seen,
/// however it was closed (Done, Skip or Back).
Future<void> showWelcomeTour(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider.notifier);
  final logger = ref.read(loggerProvider);
  await showDialog<void>(
    context: context,
    useSafeArea: false,
    builder: (_) => const WelcomeTour(),
  );
  try {
    await settings.setTourSeen();
  } on Object catch (error, stack) {
    // Not worth interrupting the user: the tour just shows again next time.
    logger.error('Could not save that the tour was seen', error, stack);
  }
}

/// The full-screen tour. Skip is on every step; the last step's button
/// closes it.
class WelcomeTour extends StatefulWidget {
  const WelcomeTour({super.key, this.steps = kTourSteps});

  final List<TourStep> steps;

  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  final PageController _pages = PageController();
  int _index = 0;

  bool get _isLast => _index == widget.steps.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    unawaited(
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final count = widget.steps.length;
    return Dialog.fullscreen(
      backgroundColor: AppColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      label: 'Welcome tour, step ${_index + 1} of $count',
                      excludeSemantics: true,
                      child: Text(
                        'WELCOME · ${_index + 1} OF $count',
                        style: kMonoLabel,
                      ),
                    ),
                  ),
                  TextButton(onPressed: _close, child: const Text('Skip')),
                ],
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _index = i),
                  children: [
                    for (final step in widget.steps) _StepPage(step: step),
                  ],
                ),
              ),
              ExcludeSemantics(
                child: _Dots(count: count, index: _index),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_index > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _goTo(_index - 1),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _isLast ? _close : () => _goTo(_index + 1),
                      child: Text(_isLast ? 'Start studying' : 'Next'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepPage extends StatelessWidget {
  const _StepPage({required this.step});

  final TourStep step;

  @override
  Widget build(BuildContext context) {
    // Scrolls when large text or a short screen does not fit it.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(step.icon, size: 32, color: AppColors.primary),
            ),
            const SizedBox(height: 20),
            Text(step.title, style: kSerifTitle, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                step.text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == index ? 20 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == index ? AppColors.primary : AppColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

/// Opens the tour once, on the first launch, after the app has started.
class WelcomeTourLauncher extends ConsumerStatefulWidget {
  const WelcomeTourLauncher({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WelcomeTourLauncher> createState() =>
      _WelcomeTourLauncherState();
}

class _WelcomeTourLauncherState extends ConsumerState<WelcomeTourLauncher> {
  @override
  void initState() {
    super.initState();
    unawaited(_showIfFirstLaunch());
  }

  /// Reads the saved flag itself rather than the settings state, which may
  /// not be loaded yet when the shell is shown without AppGate (tests, deep
  /// links). It does not start the app's startup, so it never seeds data.
  Future<void> _showIfFirstLaunch() async {
    final bool savedSeen;
    try {
      final preferences = await ref.read(sharedPreferencesProvider.future);
      savedSeen = preferences.getBool('tourSeen') ?? false;
    } on Object {
      return; // Preferences unreadable: AppGate reports it; no tour.
    }
    if (!mounted || savedSeen || ref.read(settingsProvider).tourSeen) return;
    // After the current frame, so the app is on screen behind the tour.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showWelcomeTour(context, ref));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
