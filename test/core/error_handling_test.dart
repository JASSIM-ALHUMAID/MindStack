import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/core/error_handling.dart';

/// Pumps a screen with its own messenger key and returns a handler that
/// shows its SnackBars there and records what it presented.
Future<({GlobalErrorHandler handler, List<FlutterErrorDetails> presented})>
_pumpHandler(WidgetTester tester, {Widget? body}) async {
  final key = GlobalKey<ScaffoldMessengerState>();
  final presented = <FlutterErrorDetails>[];
  var now = DateTime(2026, 12, 8, 9);
  final handler = GlobalErrorHandler(
    messengerKey: key,
    // Each call moves time on, so only the gap rule decides what is shown.
    now: () => now = now.add(const Duration(seconds: 1)),
    present: presented.add,
  );
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: key,
      home: Scaffold(body: body ?? const Text('home')),
    ),
  );
  return (handler: handler, presented: presented);
}

FlutterErrorDetails _details(String? library, {bool silent = false}) =>
    FlutterErrorDetails(
      exception: StateError('secret internals'),
      stack: StackTrace.current,
      library: library,
      silent: silent,
    );

void main() {
  testWidgets('an uncaught async error shows a plain SnackBar, never the '
      'raw error, and is marked handled', (tester) async {
    final h = await _pumpHandler(tester);

    final handled = h.handler.handlePlatformError(
      StateError('secret internals'),
      StackTrace.current,
    );
    await tester.pump();
    await tester.pump();

    expect(handled, isTrue);
    expect(find.text(kUnexpectedErrorMessage), findsOneWidget);
    expect(find.textContaining('secret internals'), findsNothing);
  });

  testWidgets('a callback error reported by Flutter is presented in the log '
      'and tells the user', (tester) async {
    final h = await _pumpHandler(tester);

    h.handler.handleFlutterError(_details('gesture'));
    await tester.pump();
    await tester.pump();

    expect(h.presented, hasLength(1));
    expect(find.text(kUnexpectedErrorMessage), findsOneWidget);
  });

  testWidgets('errors the app already handled or layout warnings are '
      'logged without a SnackBar', (tester) async {
    final h = await _pumpHandler(tester);

    h.handler
      // AppLogger reports through FlutterError with this library.
      ..handleFlutterError(_details('mindstack'))
      ..handleFlutterError(_details('rendering library'))
      ..handleFlutterError(_details('services library', silent: true));
    await tester.pump();
    await tester.pump();

    expect(h.presented, hasLength(3));
    expect(find.text(kUnexpectedErrorMessage), findsNothing);
  });

  testWidgets('a burst of errors shows one SnackBar', (tester) async {
    final h = await _pumpHandler(tester);

    for (var i = 0; i < 3; i++) {
      h.handler.handlePlatformError(StateError('$i'), StackTrace.current);
    }
    await tester.pump();
    await tester.pump();

    expect(find.text(kUnexpectedErrorMessage), findsOneWidget);
  });

  testWidgets('an error raised during build waits for the frame to end '
      'before showing the SnackBar', (tester) async {
    late GlobalErrorHandler handler;
    final key = GlobalKey<ScaffoldMessengerState>();
    handler = GlobalErrorHandler(messengerKey: key, present: (_) {});
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: key,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              handler.handleFlutterError(_details('widgets library'));
              return const Text('home');
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(kUnexpectedErrorMessage), findsOneWidget);
  });

  testWidgets('install routes Flutter, platform and build errors to the '
      'handler', (tester) async {
    final previousOnError = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    final previousBuilder = ErrorWidget.builder;
    addTearDown(() {
      FlutterError.onError = previousOnError;
      PlatformDispatcher.instance.onError = previousPlatform;
      ErrorWidget.builder = previousBuilder;
    });

    final handler = GlobalErrorHandler()..install();
    final onError = FlutterError.onError;
    final platformOnError = PlatformDispatcher.instance.onError;
    final fallback = ErrorWidget.builder(_details('widgets library'));
    // Restored before any expect: the test binding checks these itself.
    FlutterError.onError = previousOnError;
    PlatformDispatcher.instance.onError = previousPlatform;
    ErrorWidget.builder = previousBuilder;

    expect(onError, handler.handleFlutterError);
    expect(platformOnError, handler.handlePlatformError);
    expect(fallback, isA<ErrorFallback>());
  });

  testWidgets('a widget that fails to build is replaced by a plain message', (
    tester,
  ) async {
    final previousBuilder = ErrorWidget.builder;
    ErrorWidget.builder = (_) => const ErrorFallback();
    // Restored in the test body: the binding checks it before tearDown.

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(builder: (_) => throw StateError('secret internals')),
        ),
      ),
    );

    // The test binding records the build error; the user sees the fallback.
    expect(tester.takeException(), isStateError);
    expect(find.text(kWidgetErrorMessage), findsOneWidget);
    expect(find.textContaining('secret internals'), findsNothing);
    ErrorWidget.builder = previousBuilder;
  });

  testWidgets('the fallback renders without a Directionality above it', (
    tester,
  ) async {
    await tester.pumpWidget(const ErrorFallback());

    expect(find.text(kWidgetErrorMessage), findsOneWidget);
  });
}
