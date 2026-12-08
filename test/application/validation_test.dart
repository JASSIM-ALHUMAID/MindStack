import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/validation.dart';
import 'package:mindstack/domain/failures.dart';

void main() {
  test('requireText returns the text without surrounding spaces', () {
    expect(
      requireText('  Flutter  ', field: 'title', reason: 'Enter a name.'),
      'Flutter',
    );
  });

  for (final blank in ['', '   ', '\n\t ']) {
    test('requireText refuses ${blank.isEmpty ? 'empty' : 'blank'} text '
        'with the given field and reason', () {
      expect(
        () => requireText(blank, field: 'title', reason: 'Enter a name.'),
        throwsA(
          isA<InvalidInput>()
              .having((e) => e.field, 'field', 'title')
              .having((e) => e.userMessage, 'userMessage', 'Enter a name.'),
        ),
      );
    });
  }
}
