import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/reminders.dart';
import '../../route_names.dart';

/// Keeps the study reminder working once the app has started: reschedules
/// it, and opens Review when the user taps it, whether that tap started the
/// app or arrived while it was open
class ReminderTapListener extends ConsumerStatefulWidget {
  const ReminderTapListener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ReminderTapListener> createState() =>
      _ReminderTapListenerState();
}

class _ReminderTapListenerState extends ConsumerState<ReminderTapListener> {
  StreamSubscription<void>? _taps;

  @override
  void initState() {
    super.initState();
    final commands = ref.read(reminderCommandsProvider);
    _taps = commands.taps.listen((_) {
      if (mounted) _openReview();
    });
    unawaited(commands.sync());
    unawaited(
      commands.launchedFromReminder().then((launched) {
        if (launched && mounted) _openReview();
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_taps?.cancel());
    super.dispose();
  }

  void _openReview() {
    // Back to the tabs first, in case Deck Editor was open on top.
    GoRouter.maybeOf(context)?.go(RouteNames.home);
    ref.read(reminderCommandsProvider).openReview();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
