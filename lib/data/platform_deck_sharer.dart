import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/deck_sharer.dart';
import '../domain/failures.dart';
import '../domain/mindstack_file.dart';
import 'failure_mapping.dart';

/// [DeckSharer] backed by the temporary directory and share_plus.
final class PlatformDeckSharer implements DeckSharer {
  const PlatformDeckSharer();

  @override
  Future<void> share(MindstackFile file, {required String fileName}) async {
    final directory = await getTemporaryDirectory();
    final path = '${directory.path}/$fileName${MindstackFile.extension}';
    try {
      await File(path).writeAsString(file.encode());
    } on FileSystemException catch (error, stack) {
      if (isOutOfSpace(error)) {
        Error.throwWithStackTrace(StorageFull(error, stack), stack);
      }
      rethrow;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'application/json')],
        text: 'MindStack deck: ${file.deckTitle}',
      ),
    );
  }
}
