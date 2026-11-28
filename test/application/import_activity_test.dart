import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/image_import.dart';
import 'package:mindstack/application/import_activity.dart';
import 'package:mindstack/application/ocr.dart';
import 'package:mindstack/domain/image_picker.dart';
import 'package:mindstack/domain/text_recognizer.dart';

import '../support/container.dart';
import '../support/fakes.dart';

void main() {
  const oneCard = RecognizedText([RecognizedBlock('Q: What is P?\nA: Q')]);

  test('nothing running is idle', () {
    final container = makeContainer();

    expect(container.read(inboxActivityProvider), isA<InboxIdle>());
  });

  test('an image scan reports its step, progress and cancel', () async {
    final gate = Completer<void>();
    final container = makeContainer(
      overrides: [
        imagePickerProvider.overrideWithValue(
          FakeImagePicker([
            ImagesPicked([
              const FakePickedImage('/tmp/1.png'),
              const FakePickedImage('/tmp/2.png'),
            ]),
          ]),
        ),
        textRecognizerFactoryProvider.overrideWithValue(
          () => FakeTextRecognizer([oneCard, oneCard])..gate = gate,
        ),
      ],
    );
    final notifier = container.read(imageImportProvider.notifier);

    final run = notifier.import(ImageImportKind.gallery);
    await Future<void>.delayed(Duration.zero);
    final reading = container.read(inboxActivityProvider) as InboxImporting;
    expect(reading.kind, ImportKind.images);
    expect((reading.step, reading.steps), (1, 2));
    expect(reading.progress, 0.5);
    expect(reading.canCancel, isTrue);

    notifier.cancel();
    expect(
      (container.read(inboxActivityProvider) as InboxImporting).cancelling,
      isTrue,
    );
    gate.complete();
    await run;
    expect(container.read(inboxActivityProvider), isA<InboxIdle>());
  });

  test('unknown amounts have no progress and cannot be cancelled', () {
    const opening = InboxImporting(ImportKind.pdf);
    const deck = InboxImporting(ImportKind.deckFile, step: 1, steps: 1);

    expect(opening.progress, isNull);
    expect(opening.canCancel, isFalse);
    expect(deck.canCancel, isFalse);
  });
}
