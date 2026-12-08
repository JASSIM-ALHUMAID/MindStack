// How the ML Kit adapter maps the plugin's answers and failures. The native
// engine is replaced by a mock of its method channel.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/data/mlkit_text_recognizer.dart';
import 'package:mindstack/domain/text_recognizer.dart';

const _channel = MethodChannel('google_mlkit_text_recognizer');

/// One block as the plugin returns it, with no lines inside.
Map<String, Object?> _block(String text) => {
  'text': text,
  'rect': {'left': 0, 'top': 0, 'right': 10, 'bottom': 10},
  'recognizedLanguages': <Object?>[],
  'points': <Object?>[],
  'lines': <Object?>[],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late File image;
  final calls = <String>[];

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('mlkit_test');
    addTearDown(() => dir.delete(recursive: true));
    image = File('${dir.path}/slide.png')..writeAsBytesSync([0, 1, 2]);
    calls.clear();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  void answer(Object? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call.method);
          return handler(call);
        });
  }

  test(
    'blocks with text come back in order; blank blocks are dropped',
    () async {
      answer(
        (_) => {
          'text': 'Q\n\nA',
          'blocks': [
            _block('Q: What is DNA?'),
            _block('   '),
            _block('A: Genes'),
          ],
        },
      );

      final result = await MlKitTextRecognizer().recognizeText(image.path);

      expect(result, isA<RecognizedText>());
      expect((result as RecognizedText).blocks, const [
        RecognizedBlock('Q: What is DNA?'),
        RecognizedBlock('A: Genes'),
      ]);
    },
  );

  test('an image without text is noText', () async {
    answer((_) => {'text': '', 'blocks': <Object?>[]});

    final result = await MlKitTextRecognizer().recognizeText(image.path);

    expect(
      result,
      isA<RecognitionFailure>().having(
        (f) => f.kind,
        'kind',
        RecognitionFailureKind.noText,
      ),
    );
  });

  test('a missing file is unreadable without calling the engine', () async {
    answer((_) => fail('the engine must not be called'));

    final result = await MlKitTextRecognizer().recognizeText(
      '${image.parent.path}/gone.png',
    );

    expect(
      (result as RecognitionFailure).kind,
      RecognitionFailureKind.unreadable,
    );
    expect(calls, isEmpty);
  });

  test('an image the engine cannot decode is unreadable', () async {
    answer((_) => throw PlatformException(code: 'InputImageConverterError'));

    final result = await MlKitTextRecognizer().recognizeText(image.path);

    expect(
      (result as RecognitionFailure).kind,
      RecognitionFailureKind.unreadable,
    );
  });

  test('any other engine error means OCR is unavailable', () async {
    answer((_) => throw PlatformException(code: 'TextRecognizerError'));

    final result = await MlKitTextRecognizer().recognizeText(image.path);

    expect(
      (result as RecognitionFailure).kind,
      RecognitionFailureKind.engineUnavailable,
    );
  });

  test('no native plugin (desktop, tests) means OCR is unavailable', () async {
    // No mock handler: the channel throws MissingPluginException.
    final result = await MlKitTextRecognizer().recognizeText(image.path);

    expect(
      (result as RecognitionFailure).kind,
      RecognitionFailureKind.engineUnavailable,
    );
  });

  test('close releases the engine once and is safe to repeat', () async {
    answer(
      (call) => call.method == 'vision#startTextRecognizer'
          ? {
              'text': 'x',
              'blocks': [_block('x')],
            }
          : null,
    );
    final recognizer = MlKitTextRecognizer();
    await recognizer.recognizeText(image.path);

    await recognizer.close();
    await recognizer.close();

    expect(calls.where((m) => m == 'vision#closeTextRecognizer'), hasLength(1));
  });

  test('close without a native plugin does not throw', () async {
    final recognizer = MlKitTextRecognizer();
    // Creates the engine; the call itself fails with MissingPluginException.
    await recognizer.recognizeText(image.path);

    await expectLater(recognizer.close(), completes);
  });
}
