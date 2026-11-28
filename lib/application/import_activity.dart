import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deck_import.dart';
import 'image_import.dart';
import 'pdf_import.dart';

/// Which import is running
enum ImportKind { images, pdf, deckFile }

/// What the Inbox is importing right now. One import runs at a time, so the
/// screen shows a single progress row whichever source it came from
sealed class InboxActivity {
  const InboxActivity();
}

final class InboxIdle extends InboxActivity {
  const InboxIdle();
}

final class InboxImporting extends InboxActivity {
  const InboxImporting(
    this.kind, {
    this.step = 0,
    this.steps = 0,
    this.cancelling = false,
  });

  final ImportKind kind;

  /// 1-based image or page being read; 0 before the first one starts
  final int step;

  /// Images or pages in this import; 0 while not known yet
  final int steps;

  /// Cancel was tapped; the current image or page finishes first
  final bool cancelling;

  /// From 0 to 1, or null while the amount of work is not known yet
  double? get progress => steps == 0 || step == 0 ? null : step / steps;

  /// Images and PDFs stop after the current step; a deck file is read in one
  /// go, so it cannot be cancelled
  bool get canCancel => kind != ImportKind.deckFile && steps > 0;
}

/// The import in progress, derived from the deck, image and PDF imports
final inboxActivityProvider = Provider<InboxActivity>((ref) {
  if (ref.watch(pdfImportProvider) case PdfImportReading(
    :final page,
    :final pageCount,
    :final cancelling,
  )) {
    return InboxImporting(
      ImportKind.pdf,
      step: page,
      steps: pageCount,
      cancelling: cancelling,
    );
  }
  if (ref.watch(imageImportProvider) case ImageImportScanning(
    :final image,
    :final imageCount,
    :final cancelling,
  )) {
    return InboxImporting(
      ImportKind.images,
      step: image,
      steps: imageCount,
      cancelling: cancelling,
    );
  }
  if (ref.watch(deckImportProvider) is ImportReading) {
    return const InboxImporting(ImportKind.deckFile);
  }
  return const InboxIdle();
});
