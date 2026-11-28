import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/data/database/app_database.dart';
import 'package:mindstack/data/repositories/drift_card_repository.dart';
import 'package:mindstack/data/repositories/drift_draft_repository.dart';
import 'package:mindstack/domain/enums.dart';
import 'package:mindstack/domain/models/draft_card.dart';
import 'package:mindstack/domain/models/flashcard.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

// Tables exactly as schemas v1 (the phase-3 tag) and v2 created them. Only
// draft_cards changed between the two.
const _courses =
    'CREATE TABLE "courses" ("id" TEXT NOT NULL, "title" TEXT NOT NULL '
    'CHECK(LENGTH(TRIM("title")) > 0), "exam_date" TEXT NOT NULL, '
    'PRIMARY KEY ("id"))';
const _decks =
    'CREATE TABLE "decks" ("id" TEXT NOT NULL, "course_id" TEXT NOT NULL '
    'REFERENCES courses (id) ON DELETE CASCADE, "title" TEXT NOT NULL '
    'CHECK(LENGTH(TRIM("title")) > 0), PRIMARY KEY ("id"), '
    'UNIQUE (course_id, title COLLATE NOCASE))';
const _flashcards =
    'CREATE TABLE "flashcards" ("id" TEXT NOT NULL, "deck_id" TEXT NOT NULL '
    'REFERENCES decks (id) ON DELETE CASCADE, "question" TEXT NOT NULL '
    'CHECK(LENGTH(TRIM("question")) > 0), "answer" TEXT NOT NULL '
    'CHECK(LENGTH(TRIM("answer")) > 0), "source" TEXT NOT NULL, '
    '"source_ref" TEXT NULL, "interval_days" INTEGER NOT NULL DEFAULT 0 '
    'CHECK("interval_days" >= 0), "ease" REAL NOT NULL DEFAULT 2.5 '
    'CHECK("ease" >= 1.3), "repetitions" INTEGER NOT NULL DEFAULT 0 '
    'CHECK("repetitions" >= 0), "due_at" TEXT NOT NULL, "mastery" REAL '
    'NOT NULL DEFAULT 0.0 CHECK("mastery" BETWEEN 0.0 AND 1.0), '
    'PRIMARY KEY ("id"))';
const _v1DraftCards =
    'CREATE TABLE "draft_cards" ("id" TEXT NOT NULL, "source" TEXT NOT NULL, '
    '"source_ref" TEXT NOT NULL, "question" TEXT NOT NULL, '
    '"answer" TEXT NOT NULL, "selected" INTEGER NOT NULL DEFAULT 1 '
    'CHECK ("selected" IN (0, 1)), PRIMARY KEY ("id"))';
const _v2DraftCards =
    'CREATE TABLE "draft_cards" ("id" TEXT NOT NULL, "source" TEXT NOT NULL, '
    '"source_ref" TEXT NOT NULL, "question" TEXT NOT NULL, '
    '"answer" TEXT NOT NULL, "selected" INTEGER NOT NULL DEFAULT 1 '
    'CHECK ("selected" IN (0, 1)), "position" INTEGER NOT NULL, '
    'PRIMARY KEY ("id"))';

/// Opens [AppDatabase] on an old file at [version], prepared by [fill].
AppDatabase _openOld(int version, void Function(Database raw) fill) {
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_courses);
          raw.execute(_decks);
          raw.execute(_flashcards);
          raw.execute(version == 1 ? _v1DraftCards : _v2DraftCards);
          fill(raw);
          raw.execute('PRAGMA user_version = $version');
        },
      ),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(db.close);
  return db;
}

/// A v1 file holding drafts [ids], inserted in order.
AppDatabase _openV1(List<String> ids) => _openOld(1, (raw) {
  for (final id in ids) {
    raw.execute(
      'INSERT INTO draft_cards (id, source, source_ref, question, '
      "answer, selected) VALUES (?, 'slide', 'Page 1', ?, ?, 1)",
      [id, 'Q $id', 'A $id'],
    );
  }
});

/// A v2 file holding one card and one draft.
AppDatabase _openV2() => _openOld(2, (raw) {
  raw.execute("INSERT INTO courses VALUES ('c', 'Biology', '2026-12-20')");
  raw.execute("INSERT INTO decks VALUES ('d', 'c', 'Cells')");
  raw.execute(
    'INSERT INTO flashcards (id, deck_id, question, answer, source, due_at) '
    "VALUES ('card', 'd', 'Q old', 'A old', 'manual', "
    "'2026-11-28T10:00:00.000Z')",
  );
  raw.execute(
    'INSERT INTO draft_cards (id, source, source_ref, question, answer, '
    "selected, position) VALUES ('draft', 'pdf', 'Page 1', 'Q d', 'A d', 1, 1)",
  );
});

Future<int> _version(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA user_version').getSingle();
  return row.data.values.single as int;
}

void main() {
  test('upgrading v1 keeps every draft in its order', () async {
    final db = _openV1(['c', 'a', 'b']);
    final drafts = await DriftDraftRepository(db).watchAll().first;

    expect([for (final d in drafts) d.id], ['c', 'a', 'b']);
    expect([for (final d in drafts) d.position], [1, 2, 3]);
    expect(drafts.first.question, 'Q c');
    expect(drafts.every((d) => !d.isMultipleChoice), isTrue);
  });

  test('after upgrading v1 the version is 3 and new drafts append', () async {
    final db = _openV1(['a']);
    final repo = DriftDraftRepository(db);

    await repo.insertAll([
      const DraftCard(
        id: 'n',
        source: CardSource.shared,
        sourceRef: 'Deck',
        question: 'Q n',
        answer: 'A n',
        choices: ['A n', 'B n'],
        correctIndex: 0,
      ),
    ]);

    expect(await _version(db), 3);
    final drafts = await repo.watchAll().first;
    expect([for (final d in drafts) d.id], ['a', 'n']);
    expect(drafts.last.choices, ['A n', 'B n']);
  });

  test('upgrading v2 keeps cards and drafts as plain cards', () async {
    final db = _openV2();

    final card = await DriftCardRepository(db).byId('card');
    final draft = (await DriftDraftRepository(db).watchAll().first).single;

    expect(await _version(db), 3);
    expect(card.question, 'Q old');
    expect(card.choices, isEmpty);
    expect(card.correctIndex, isNull);
    expect(draft.question, 'Q d');
    expect(draft.choices, isEmpty);
  });

  test('after upgrading v2 a multiple-choice card round-trips', () async {
    final db = _openV2();
    final cards = DriftCardRepository(db);

    await cards.insert(
      Flashcard(
        id: 'mcq',
        deckId: 'd',
        question: 'Which is a language?',
        answer: 'Python',
        choices: const ['HTML', 'Python'],
        correctIndex: 1,
        dueAt: DateTime(2026, 11, 29),
      ),
    );

    final stored = await cards.byId('mcq');
    expect(stored.choices, ['HTML', 'Python']);
    expect(stored.correctIndex, 1);
  });
}
