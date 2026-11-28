import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/enums.dart';
import '../domain/models/draft_card.dart';

/// The drafts one import added, so they can be discarded together
@immutable
class ImportBatch {
  const ImportBatch({
    required this.source,
    required this.sourceRef,
    required this.draftIds,
  });

  /// Where the drafts came from; one import has one source
  final CardSource source;

  /// The first draft's reference, for example the shared deck's title
  final String sourceRef;

  final Set<String> draftIds;

  /// The drafts of this batch still in [drafts], in Inbox order. Saved or
  /// deleted drafts drop out on their own
  List<DraftCard> remainingIn(List<DraftCard> drafts) => [
    for (final draft in drafts)
      if (draftIds.contains(draft.id)) draft,
  ];
}

/// The most recent import, kept in memory until the next one. Not stored:
/// after a restart the Inbox simply has no "last import"
final lastImportProvider = NotifierProvider<LastImportNotifier, ImportBatch?>(
  LastImportNotifier.new,
);

final class LastImportNotifier extends Notifier<ImportBatch?> {
  @override
  ImportBatch? build() => null;

  /// Remembers [drafts] as the latest import; an empty list changes nothing
  void record(List<DraftCard> drafts) {
    if (drafts.isEmpty) return;
    state = ImportBatch(
      source: drafts.first.source,
      sourceRef: drafts.first.sourceRef,
      draftIds: {for (final draft in drafts) draft.id},
    );
  }

  void forget() => state = null;
}
