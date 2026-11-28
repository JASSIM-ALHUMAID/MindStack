import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/choices.dart';
import '../domain/enums.dart';
import '../domain/failures.dart';
import '../domain/mindstack_file.dart';
import '../domain/models/draft_card.dart';
import '../domain/models/flashcard.dart';
import 'core_providers.dart';
import 'import_batch.dart';
import 'services.dart';
import 'validation.dart';

/// Live list of OCR drafts awaiting a decision.
final draftsProvider = StreamProvider<List<DraftCard>>(
  (ref) => ref.watch(draftRepositoryProvider).watchAll(),
);

/// OCR progress from 0 to 1 while a scan runs, or null when none is running.
final ocrProgressProvider = StateProvider<double?>((ref) => null);

/// Writes to the draft inbox.
final inboxCommandsProvider = Provider<InboxCommands>(InboxCommands.new);

/// Operations on the OCR draft inbox.
final class InboxCommands {
  /// Creates the commands reading its dependencies from [_ref] at call time.
  const InboxCommands(this._ref);

  final Ref _ref;

  /// Flips whether draft [id] is ticked.
  ///
  /// Throws [NotFound] if the draft does not exist and [StorageFailure] if
  /// the write fails.
  Future<void> toggle(String id) =>
      _ref.read(draftRepositoryProvider).toggleSelected(id);

  /// Deletes every draft.
  ///
  /// Throws [StorageFailure] if the write fails.
  Future<void> clear() => _ref.read(draftRepositoryProvider).clear();

  /// Adds [drafts] to the Inbox in one atomic batch and remembers them as
  /// the last import, so they can be discarded together
  Future<void> addDrafts(List<DraftCard> drafts) async {
    await _ref.read(draftRepositoryProvider).insertAll(drafts);
    _ref.read(lastImportProvider.notifier).record(drafts);
  }

  Future<void> deleteDraft(String id) =>
      _ref.read(draftRepositoryProvider).delete([id]);

  /// Undoes [deleteDraft]. A draft read from [draftsProvider] keeps its
  /// position, so it returns to the place it was deleted from.
  Future<void> restoreDraft(DraftCard draft) =>
      _ref.read(draftRepositoryProvider).insertAll([draft]);

  /// Deletes [drafts] together, for "Discard these" on the last import.
  ///
  /// Throws [StorageFailure] if the write fails; nothing is deleted then.
  Future<void> discardDrafts(List<DraftCard> drafts) async {
    await _ref.read(draftRepositoryProvider).delete([
      for (final draft in drafts) draft.id,
    ]);
    _ref.read(lastImportProvider.notifier).forget();
  }

  /// Undoes [discardDrafts]: the drafts return to their places and are the
  /// last import again
  Future<void> restoreDrafts(List<DraftCard> drafts) async {
    await _ref.read(draftRepositoryProvider).insertAll(drafts);
    _ref.read(lastImportProvider.notifier).record(drafts);
  }

  /// Saves the edited text. With [choices], the draft is multiple choice and
  /// its answer is the choice at [correctIndex]; [answer] is ignored then.
  ///
  /// Throws [InvalidInput] for a blank question or answer, or choices that
  /// are not 2 to 4 filled-in options with one marked, and [NotFound] if the
  /// draft is gone.
  Future<void> updateDraft({
    required String id,
    required String question,
    required String answer,
    List<String> choices = const [],
    int? correctIndex,
  }) async {
    final q = requireText(
      question,
      field: 'question',
      reason: 'Enter a question.',
    );
    final trimmed = [for (final c in choices) c.trim()];
    if (trimmed.isNotEmpty && !validChoices(trimmed, correctIndex)) {
      throw const InvalidInput(
        field: 'choices',
        reason: 'Fill in 2 to 4 choices and mark the right one.',
      );
    }
    final a = trimmed.isEmpty
        ? requireText(answer, field: 'answer', reason: 'Enter an answer.')
        : trimmed[correctIndex!];
    await _ref
        .read(draftRepositoryProvider)
        .updateText(
          id,
          question: q,
          answer: a,
          choices: trimmed,
          correctIndex: trimmed.isEmpty ? null : correctIndex,
        );
  }

  /// Adds every card of a `.mindstack` file as a ticked draft and returns the
  /// parsed deck. A file keeps multiple-choice options inside the question,
  /// so they are split off again here.
  ///
  /// Throws [InvalidInput] with the reason the file is unreadable; no drafts
  /// are added then.
  Future<MindstackFile> importDeck(String fileText) async {
    final MindstackFile deck;
    try {
      deck = MindstackFile.parse(fileText);
    } on FormatException catch (e) {
      throw InvalidInput(field: 'file', reason: e.message);
    }
    final ids = _ref.read(idGeneratorProvider);
    await addDrafts([
      for (final c in deck.cards)
        if (splitChoices(c.question, c.answer) case final mcq?)
          DraftCard(
            id: ids.newId(),
            source: CardSource.shared,
            sourceRef: deck.deckTitle,
            question: mcq.question,
            answer: mcq.choices[mcq.correctIndex],
            choices: mcq.choices,
            correctIndex: mcq.correctIndex,
          )
        else
          DraftCard(
            id: ids.newId(),
            source: CardSource.shared,
            sourceRef: deck.deckTitle,
            question: c.question,
            answer: c.answer,
          ),
    ]);
    return deck;
  }

  /// Turns the ticked drafts into cards in [deckId], due now, and deletes
  /// those drafts, in one transaction. Returns the number saved.
  ///
  /// Throws [InvalidInput] when no draft is ticked, [NotFound] if the deck
  /// does not exist, and [StorageFailure] if a write fails. Nothing is
  /// changed on failure.
  Future<int> saveSelectedTo(String deckId) {
    return _ref.read(transactionRunnerProvider).run(() async {
      final drafts = await _ref.read(draftRepositoryProvider).selected();
      if (drafts.isEmpty) {
        throw const InvalidInput(
          field: 'drafts',
          reason: 'Tick at least one draft to save.',
        );
      }
      final ids = _ref.read(idGeneratorProvider);
      final now = _ref.read(clockProvider).now();
      await _ref.read(cardRepositoryProvider).insertAll([
        for (final d in drafts)
          Flashcard(
            id: ids.newId(),
            deckId: deckId,
            question: d.question,
            answer: d.answer,
            choices: d.choices,
            correctIndex: d.correctIndex,
            source: d.source,
            sourceRef: d.sourceRef,
            dueAt: now,
          ),
      ]);
      await _ref.read(draftRepositoryProvider).delete([
        for (final d in drafts) d.id,
      ]);
      return drafts.length;
    });
  }
}
