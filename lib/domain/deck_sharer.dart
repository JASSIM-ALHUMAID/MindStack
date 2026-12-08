import 'mindstack_file.dart';

/// Hands a deck to the system share sheet as a `.mindstack` file.
abstract interface class DeckSharer {
  /// Writes [file] to a temporary file named after [fileName] and opens the
  /// share sheet. Completes when the sheet closes.
  ///
  /// Throws `StorageFull` when there is no space for the file; other errors
  /// propagate and the caller must log them and show a plain message.
  Future<void> share(MindstackFile file, {required String fileName});
}
