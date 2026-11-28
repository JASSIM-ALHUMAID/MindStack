import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/import_batch.dart';
import 'package:mindstack/application/inbox.dart';
import 'package:mindstack/application/library.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/models/draft_card.dart';

import '../support/container.dart';

DraftCard _draft(String id, {CardSource source = CardSource.slide}) =>
    DraftCard(
      id: id,
      source: source,
      sourceRef: 'Screenshot 1',
      question: 'Q $id',
      answer: 'A $id',
    );

Future<List<DraftCard>> _stored(ProviderContainer container) =>
    container.read(draftRepositoryProvider).watchAll().first;

const _deck = '''
{"deckTitle": "Biology", "cards": [
  {"question": "Q1", "answer": "A1", "source": "manual"},
  {"question": "Q2", "answer": "A2", "source": "manual"}
]}
''';

void main() {
  test('adding drafts records them as the last import', () async {
    final container = makeContainer();

    await container.read(inboxCommandsProvider).addDrafts([
      _draft('a'),
      _draft('b'),
    ]);

    final batch = container.read(lastImportProvider)!;
    expect(batch.draftIds, {'a', 'b'});
    expect(batch.source, CardSource.slide);
  });

  test('a newer import replaces the last one', () async {
    final container = makeContainer();
    final commands = container.read(inboxCommandsProvider);

    await commands.addDrafts([_draft('a')]);
    await commands.addDrafts([_draft('b', source: CardSource.pdf)]);

    final batch = container.read(lastImportProvider)!;
    expect(batch.draftIds, {'b'});
    expect(batch.source, CardSource.pdf);
  });

  test('a shared deck import is recorded with its title', () async {
    final container = makeContainer();

    await container.read(inboxCommandsProvider).importDeck(_deck);

    final batch = container.read(lastImportProvider)!;
    expect(batch.draftIds, hasLength(2));
    expect((batch.source, batch.sourceRef), (CardSource.shared, 'Biology'));
  });

  test('discard deletes only the batch; restore brings it back', () async {
    final container = makeContainer();
    final commands = container.read(inboxCommandsProvider);
    await commands.addDrafts([_draft('old')]);
    await commands.addDrafts([_draft('a'), _draft('b')]);
    final batch = container
        .read(lastImportProvider)!
        .remainingIn(await _stored(container));

    await commands.discardDrafts(batch);

    expect([for (final d in await _stored(container)) d.id], ['old']);
    expect(container.read(lastImportProvider), isNull);

    await commands.restoreDrafts(batch);

    expect(
      [for (final d in await _stored(container)) d.id],
      ['old', 'a', 'b'],
      reason: 'restored drafts keep their places',
    );
    expect(container.read(lastImportProvider)!.draftIds, {'a', 'b'});
  });

  test('saved drafts drop out of the remaining batch', () async {
    final container = makeContainer();
    final commands = container.read(inboxCommandsProvider);
    final library = container.read(libraryCommandsProvider);
    final course = await library.createCourse(
      title: 'Course',
      examDate: DateTime(2026, 12, 1),
    );
    final deck = await library.createDeck(courseId: course, title: 'Deck');
    await commands.addDrafts([_draft('a'), _draft('b')]);
    await commands.toggle('b');

    await commands.saveSelectedTo(deck);

    final remaining = container
        .read(lastImportProvider)!
        .remainingIn(await _stored(container));
    expect([for (final d in remaining) d.id], ['b']);
  });

  test('an empty import records nothing', () async {
    final container = makeContainer();

    await container.read(inboxCommandsProvider).addDrafts(const []);

    expect(container.read(lastImportProvider), isNull);
  });
}
