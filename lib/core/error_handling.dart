import 'dart:developer' as developer;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';

/// Shown when an error escaped every screen's own handling.
const String kUnexpectedErrorMessage =
    'Something went wrong. Please try again.';

/// Shown in place of a widget that failed to build.
const String kWidgetErrorMessage = "This part of the screen couldn't be shown.";

/// The app's root [ScaffoldMessenger], so errors raised outside any screen can
/// still tell the user something went wrong.
final GlobalKey<ScaffoldMessengerState> rootMessengerKey =
    GlobalKey<ScaffoldMessengerState>(debugLabel: 'rootMessenger');

/// The last line of defence for errors that no flow caught.
///
/// Every error is logged with full detail. The user never sees the raw error:
/// a widget that fails to build is replaced by [ErrorFallback], and an error
/// raised from a callback or a future nobody awaited shows
/// [kUnexpectedErrorMessage] in a SnackBar.
///
/// Errors that [AppLogger] already reported (library `mindstack`) were
/// handled by their flow, which told the user itself, so they are logged
/// only. Layout overflow and other rendering reports are developer warnings
/// and are logged only too.
final class GlobalErrorHandler {
  /// Creates a handler that shows its SnackBar through [messengerKey].
  GlobalErrorHandler({
    GlobalKey<ScaffoldMessengerState>? messengerKey,
    this.snackBarGap = const Duration(seconds: 4),
    DateTime Function()? now,
    void Function(FlutterErrorDetails details)? present,
  }) : _messengerKey = messengerKey ?? rootMessengerKey,
       _now = now ?? DateTime.now,
       _present = present ?? FlutterError.presentError;

  final GlobalKey<ScaffoldMessengerState> _messengerKey;
  final DateTime Function() _now;
  final void Function(FlutterErrorDetails details) _present;

  /// A burst of errors (for example one per frame) shows a single SnackBar.
  final Duration snackBarGap;

  DateTime? _lastShown;
  bool _showPending = false;

  /// Libraries whose reports were already handled or are developer warnings.
  static const _logOnlyLibraries = {'mindstack', 'rendering library'};

  /// `dart:developer` severity for errors (matches `Level.SEVERE`).
  static const int _severe = 1000;

  /// Routes Flutter, platform and widget build errors through this handler.
  void install() {
    FlutterError.onError = handleFlutterError;
    PlatformDispatcher.instance.onError = handlePlatformError;
    ErrorWidget.builder = (details) => const ErrorFallback();
  }

  /// For errors Flutter caught: build, layout, gestures, and [AppLogger].
  void handleFlutterError(FlutterErrorDetails details) {
    // Keeps Flutter's own console dump, which also reaches the test binding.
    _present(details);
    if (details.library == 'mindstack') return; // AppLogger logged it already.
    _log(
      'Uncaught Flutter error${_from(details.library)}',
      details.exception,
      details.stack,
    );
    if (details.silent || _logOnlyLibraries.contains(details.library)) return;
    _tellUser();
  }

  /// For errors nothing caught, such as a future that was never awaited.
  /// Returns true: the error was handled and the app keeps running.
  bool handlePlatformError(Object error, StackTrace stack) {
    _log('Uncaught async error', error, stack);
    _tellUser();
    return true;
  }

  static String _from(String? library) => library == null ? '' : ' in $library';

  void _log(String message, Object error, StackTrace? stack) {
    developer.log(
      message,
      name: 'mindstack',
      level: _severe,
      error: error,
      stackTrace: stack,
    );
  }

  void _tellUser() {
    final now = _now();
    final last = _lastShown;
    if (_showPending || (last != null && now.difference(last) < snackBarGap)) {
      return;
    }
    _lastShown = now;
    _showPending = true;
    // The error may come from the middle of a build or layout, when showing
    // a SnackBar is not allowed, so it waits for the end of the frame.
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _showPending = false;
        _messengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(kUnexpectedErrorMessage)),
          );
      })
      ..ensureVisualUpdate();
  }
}

/// Replaces a widget that failed to build. Shows a short plain message and
/// never the error itself, which is in the log.
///
/// It may be built where there is no [Directionality] or [Material] above it,
/// so it brings its own.
class ErrorFallback extends StatelessWidget {
  /// Creates the fallback.
  const ErrorFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: const ColoredBox(
        color: AppColors.card,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              kWidgetErrorMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 14,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
