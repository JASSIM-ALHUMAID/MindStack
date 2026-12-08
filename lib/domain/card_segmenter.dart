import 'choices.dart';
import 'text_recognizer.dart';

/// One question/answer pair found in recognised text
class CardSegment {
  const CardSegment({
    required this.question,
    required this.answer,
    this.choices = const [],
    this.correctIndex,
  });

  final String question;

  /// For a multiple-choice card, the text of the correct choice
  final String answer;

  /// Multiple-choice options without their `A.` labels; empty otherwise
  final List<String> choices;

  /// Index into [choices] of the correct one; null when there are none
  final int? correctIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardSegment &&
          other.question == question &&
          other.answer == answer &&
          sameChoices(other.choices, choices) &&
          other.correctIndex == correctIndex;

  @override
  int get hashCode =>
      Object.hash(question, answer, Object.hashAll(choices), correctIndex);

  @override
  String toString() =>
      'CardSegment(question: $question, answer: $answer, '
      'choices: $choices, correctIndex: $correctIndex)';
}

/// Turns recognised text into question/answer cards.
///
/// A card needs a clear prompt:
/// 1. `Q:`/`Question:` followed by `A:`/`Ans:`/`Answer:`.
/// 2. A question line ending in `?` followed by body lines.
/// 3. Up to four choices A-D followed by an `Answer:`/`Ans:` line.
///
/// Headings, bullets without a question and plain paragraphs are ignored:
/// they do not give a card a prompt, so the draft would be noise. When the
/// answer names one of the MCQ choices, the choices become their own fields;
/// otherwise they stay in the question text.
///
/// Camera photos pick up app chrome around the slide, so lines like
/// `Find tools`, a lone `Ctrl+K` or an app name are dropped. Labelled lines
/// and bulleted app names stay, and so does a lone shortcut or app name when
/// the question has no answer yet, since it may be the answer. A labelled
/// question that already ends in `?` takes no more lines before its answer,
/// and an MCQ ends as soon as its answer names a choice.
final class CardSegmenter {
  const CardSegmenter();

  static final _questionLabel = RegExp(
    r'^(?:Q|Question)\s*\d*\s*[:.)]\s*',
    caseSensitive: false,
  );
  static final _answerLabel = RegExp(
    r'^(?:A|Ans|Answer)\s*\d*\s*:\s*',
    caseSensitive: false,
  );
  static final _bullet = RegExp(r'^(?:[-*•·–—]\s+|\d+[.)]\s+)');
  static final _pageNumber = RegExp(r'^(?:[-–—]\s*)?\d{1,4}(?:\s*[-–—])?$');
  static final _slideNumber = RegExp(r'^\d+\s*/\s*\d+$');
  static final _pageLabel = RegExp(
    r'^(?:page|pg\.?|p\.)\s*\d+(\s+of\s+\d+)?$',
    caseSensitive: false,
  );
  static final _slideLabel = RegExp(
    r'^slide\s+\d+(\s+of\s+\d+)?$',
    caseSensitive: false,
  );
  static final _punctuatedNumber = RegExp(r'^\d{1,4}[.)]$');
  static final _option = RegExp(r'^\(?[A-Da-d][.)]\s+\S');
  static final _optionLabel = RegExp(r'^\(?([A-Da-d])[.)]\s*');
  static final _bareAnswerLetter = RegExp(r'^\(?([A-Da-d])[.)]?\s*$');
  static final _commandSearch = RegExp(
    r'^(?:\S{1,2}\s+)?'
    r'(?:find tools?|search (?:tools|commands)|type a command)'
    r'(?:\s+(?:and|or)\s+(?:co\S*(?:\s+mands?)?|search))?'
    r'(?:\s+(?:ctrl|cmd|⌘)\s*[+e]?\s*[a-z0-9])?[.…]*$',
    caseSensitive: false,
  );
  static final _shortcutOnly = RegExp(
    r'^(?:ctrl|cmd|⌘)\s*[+e]?\s*[a-z0-9]$',
    caseSensitive: false,
  );
  static final _appNameOnly = RegExp(
    r'^(?:\S{1,2}\s+)?(?:discord|slack|microsoft teams|teams|zoom|whatsapp|'
    r'telegram|google chrome|chrome|safari|firefox|microsoft edge|notion|'
    r'outlook|gmail|youtube)$',
    caseSensitive: false,
  );
  static final _questionStart = RegExp(
    r'^(?:what|why|how|when|where|who|whom|whose|which|explain|define|describe|list|name|give|state|calculate)\b',
    caseSensitive: false,
  );
  static final _hasLetterOrDigit = RegExp(r'[A-Za-z0-9]');
  static final _spaces = RegExp(r' +');
  static final _whitespace = RegExp(r'\s+');

  /// Returns the cards found in [blocks], in reading order.
  ///
  /// Blocks are read in the order given. A question or answer may continue
  /// across a block boundary.
  List<CardSegment> segment(List<RecognizedBlock> blocks) =>
      _run(blocks).segments;

  /// Whether [blocks] end with a question that has no answer yet
  bool endsWithOpenQuestion(List<RecognizedBlock> blocks) => _run(blocks).open;

  /// Whether [line] is a Q/A label, an MCQ choice or a question
  bool isCardLine(String line) {
    final cleaned = _clean(line);
    if (cleaned == null) return false;
    return _questionLabel.hasMatch(cleaned) ||
        _answerLabel.hasMatch(cleaned) ||
        _option.hasMatch(cleaned) ||
        cleaned.endsWith('?');
  }

  /// Whether [line] starts with an answer label
  bool isAnswerLine(String line) {
    final cleaned = _clean(line);
    return cleaned != null && _answerLabel.hasMatch(cleaned);
  }

  ({List<CardSegment> segments, bool open}) _run(List<RecognizedBlock> blocks) {
    final cleaned = <_Line>[];
    for (var block = 0; block < blocks.length; block++) {
      final text = blocks[block].text
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n');
      for (final rawLine in text.split('\n')) {
        final line = _clean(rawLine);
        if (line == null) continue;
        cleaned.add(
          _Line(line, block: block, isChrome: _isLoneChrome(rawLine)),
        );
      }
    }
    final content = [
      for (final line in cleaned)
        if (!line.isChrome) line,
    ];
    final options = {
      for (var i = 0; i < content.length; i++)
        if (_inOptionRun(content, i)) content[i],
    };

    final segments = <CardSegment>[];
    final emitted = <String>{};
    String? question;
    final answer = <String>[];
    final choices = <String>[];
    var collectingQuestion = false;
    var collectingAnswer = false;
    var answerFromLabel = false;
    var guessedAnswer = false;

    void flush() {
      final card = _card(question?.trim() ?? '', answer, choices);
      final q = card.question;
      final a = card.answer;
      if (q.isNotEmpty && a.isNotEmpty && emitted.add('$q\u0000$a')) {
        segments.add(card);
      }
      question = null;
      answer.clear();
      choices.clear();
      collectingQuestion = false;
      collectingAnswer = false;
      answerFromLabel = false;
      guessedAnswer = false;
    }

    // A real answer or choices follow, so the lone line was only chrome
    void dropGuess() {
      if (guessedAnswer && answer.length == 1) answer.clear();
      guessedAnswer = false;
    }

    var previousBlock = -1;
    for (final line in cleaned) {
      if (line.isChrome) {
        if (!collectingAnswer || answer.isNotEmpty) continue;
        if (choices.isNotEmpty &&
            !(answerFromLabel && _namesChoice([line.text], choices))) {
          continue;
        }
        guessedAnswer = !answerFromLabel;
      }

      final startsBlock = line.block != previousBlock;
      previousBlock = line.block;

      if (options.contains(line)) {
        if (question == null) continue;
        dropGuess();
        choices.add(line.text);
        continue;
      }

      final questionLabel = _questionLabel.firstMatch(line.text);
      if (questionLabel != null) {
        flush();
        question = line.text.substring(questionLabel.end).trim();
        collectingQuestion = true;
        continue;
      }

      final answerLabel = _answerLabel.firstMatch(line.text);
      if (answerLabel != null) {
        if (question == null) continue;
        dropGuess();
        final text = line.text.substring(answerLabel.end).trim();
        if (text.isNotEmpty) answer.add(text);
        collectingQuestion = false;
        collectingAnswer = true;
        answerFromLabel = true;
        if (_namesChoice(answer, choices)) flush();
        continue;
      }

      final isQuestion = line.text.endsWith('?');
      if (collectingQuestion) {
        final current = question?.trim() ?? '';
        if (isQuestion && current.endsWith('?')) {
          // The previous question already ended; this line is a new one
          flush();
          question = line.text;
          collectingAnswer = true;
        } else if (!current.endsWith('?')) {
          question = '$current ${line.text}'.trim();
        }
        continue;
      }

      if (collectingAnswer && isQuestion) {
        final startsQuestion =
            startsBlock ||
            (!answerFromLabel && _questionStart.hasMatch(line.text));
        if (startsQuestion) {
          flush();
          question = line.text;
          collectingAnswer = true;
        } else {
          answer.add(line.text);
        }
        continue;
      }

      if (isQuestion && line.text.split(_whitespace).length >= 2) {
        flush();
        question = line.text;
        collectingAnswer = true;
        continue;
      }

      if (collectingAnswer) {
        answer.add(line.text);
        if (_namesChoice(answer, choices)) flush();
      }
    }

    final last = question;
    final unanswered = answer.isEmpty || (guessedAnswer && answer.length == 1);
    final open = last != null && last.trim().isNotEmpty && unanswered;
    flush();
    return (segments: segments, open: open);
  }

  /// An option counts only when another option is adjacent
  bool _inOptionRun(List<_Line> lines, int index) {
    if (!_option.hasMatch(lines[index].text)) return false;
    final before = index > 0 && _option.hasMatch(lines[index - 1].text);
    final after =
        index + 1 < lines.length && _option.hasMatch(lines[index + 1].text);
    return before || after;
  }

  /// The card for [question]. MCQ choices get their own fields when the
  /// answer names one of them; otherwise they stay in the question text.
  CardSegment _card(
    String question,
    List<String> answer,
    List<String> choices,
  ) {
    final raw = answer.join('\n').trim();
    final index = _choiceIndex(answer, choices);
    if (index == null || question.isEmpty) {
      return CardSegment(
        question: [question, ...choices].join('\n').trim(),
        answer: raw,
      );
    }
    final texts = [
      for (final choice in choices) choice.replaceFirst(_optionLabel, ''),
    ];
    return CardSegment(
      question: question,
      answer: texts[index],
      choices: texts,
      correctIndex: index,
    );
  }

  bool _namesChoice(List<String> answer, List<String> choices) =>
      _choiceIndex(answer, choices) != null;

  /// The choice named by a one-line [answer]: its letter (`B`), its whole
  /// line (`B. Python`) or its text (`Python`)
  int? _choiceIndex(List<String> answer, List<String> choices) {
    if (answer.length != 1 || choices.isEmpty) return null;
    final raw = answer.single.trim();
    final letter = _bareAnswerLetter.firstMatch(raw)?.group(1)?.toUpperCase();
    for (var i = 0; i < choices.length; i++) {
      final label = _optionLabel.firstMatch(choices[i]);
      if (letter != null) {
        if (label?.group(1)?.toUpperCase() == letter) return i;
        continue;
      }
      final text = choices[i].replaceFirst(_optionLabel, '');
      if (_same(raw, choices[i]) || _same(raw, text)) return i;
    }
    return null;
  }

  bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  /// Normalises [raw] and returns null for blank lines, page furniture and
  /// command search boxes
  String? _clean(String raw) {
    final cleaned = _collapse(raw);
    if (cleaned.isEmpty) return null;
    if (_isFurniture(cleaned) || _isCommandSearch(cleaned)) return null;

    final line = cleaned.replaceFirst(_bullet, '').trim();
    if (line.isEmpty || !_hasLetterOrDigit.hasMatch(line)) return null;
    if (_isFurniture(line)) return null;
    return line;
  }

  bool _isFurniture(String line) =>
      _pageNumber.hasMatch(line) ||
      _slideNumber.hasMatch(line) ||
      _pageLabel.hasMatch(line) ||
      _slideLabel.hasMatch(line) ||
      _punctuatedNumber.hasMatch(line);

  String _collapse(String raw) =>
      raw.replaceAll('\t', ' ').replaceAll(_spaces, ' ').trim();

  bool _isLabelled(String line) =>
      _questionLabel.hasMatch(line) ||
      _answerLabel.hasMatch(line) ||
      _option.hasMatch(line);

  bool _isCommandSearch(String line) =>
      !_isLabelled(line) && _commandSearch.hasMatch(line);

  /// Whether [raw] is only a shortcut or an app name
  bool _isLoneChrome(String raw) {
    final line = _collapse(raw);
    return !_isLabelled(line) &&
        !_bullet.hasMatch(line) &&
        (_shortcutOnly.hasMatch(line) || _appNameOnly.hasMatch(line));
  }
}

/// A cleaned line and whether it is only a shortcut or an app name
final class _Line {
  const _Line(this.text, {required this.block, required this.isChrome});

  final String text;
  final int block;
  final bool isChrome;
}
