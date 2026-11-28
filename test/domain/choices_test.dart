import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/domain/choices.dart';

void main() {
  test('choices are written back into the question with labels', () {
    expect(
      questionWithChoices('Which is a language?', ['HTML', 'Python']),
      'Which is a language?\nA. HTML\nB. Python',
    );
  });

  group('splitChoices', () {
    test('reads back what questionWithChoices wrote', () {
      final question = questionWithChoices('Which?', ['HTML', 'Python', 'CSS']);

      final split = splitChoices(question, 'Python');

      expect(split?.question, 'Which?');
      expect(split?.choices, ['HTML', 'Python', 'CSS']);
      expect(split?.correctIndex, 1);
    });

    test('an answer can name the whole choice line, in any case', () {
      expect(
        splitChoices('Which?\na) HTML\nb) Python', 'B) PYTHON')?.correctIndex,
        1,
      );
    });

    test('a question keeps a multi-line stem', () {
      expect(
        splitChoices(
          'Look at the code.\nWhat does it print?\nA. 1\nB. 2',
          '2',
        )?.question,
        'Look at the code.\nWhat does it print?',
      );
    });

    test('nothing is split without a matching answer', () {
      expect(splitChoices('Which?\nA. HTML\nB. Python', 'Java'), isNull);
    });

    test('labels must run A, B, C in order', () {
      expect(splitChoices('Which?\nA. HTML\nC. Python', 'HTML'), isNull);
    });

    test('one labelled line is not a choice list', () {
      expect(splitChoices('Which?\nA. HTML', 'HTML'), isNull);
    });

    test('a plain question is left alone', () {
      expect(splitChoices('What is osmosis?', 'Water movement'), isNull);
      expect(splitChoices('A. HTML\nB. Python', 'HTML'), isNull);
    });
  });

  group('validChoices', () {
    test('a plain card has no choices and no index', () {
      expect(validChoices(const [], null), isTrue);
      expect(validChoices(const [], 0), isFalse);
    });

    test('two to four filled-in choices with one marked', () {
      expect(validChoices(const ['a', 'b'], 1), isTrue);
      expect(validChoices(const ['a', 'b', 'c', 'd'], 3), isTrue);
      expect(validChoices(const ['a'], 0), isFalse);
      expect(validChoices(const ['a', 'b', 'c', 'd', 'e'], 0), isFalse);
      expect(validChoices(const ['a', ' '], 0), isFalse);
      expect(validChoices(const ['a', 'b'], null), isFalse);
      expect(validChoices(const ['a', 'b'], 2), isFalse);
    });
  });
}
