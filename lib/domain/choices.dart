// Multiple-choice cards store their choices without the `A.` labels.

const int kMinChoices = 2;
const int kMaxChoices = 4;

/// `A`, `B`, `C` or `D` for choice [index]
String choiceLetter(int index) => String.fromCharCode(0x41 + index);

/// [question] followed by one labelled line per choice, for places that only
/// hold plain text, such as a shared `.mindstack` file
String questionWithChoices(String question, List<String> choices) => [
  question,
  for (var i = 0; i < choices.length; i++) '${choiceLetter(i)}. ${choices[i]}',
].join('\n');

/// Whether [choices] and [correctIndex] describe a usable multiple-choice
/// card: 2 to 4 non-blank choices and an index that points at one of them.
/// No choices and no index is a plain card, which is also valid.
bool validChoices(List<String> choices, int? correctIndex) {
  if (choices.isEmpty) return correctIndex == null;
  return choices.length >= kMinChoices &&
      choices.length <= kMaxChoices &&
      choices.every((c) => c.trim().isNotEmpty) &&
      correctIndex != null &&
      correctIndex >= 0 &&
      correctIndex < choices.length;
}

final _choiceLine = RegExp(r'^\(?([A-Da-d])[.)]\s+(\S.*)$');

/// The reverse of [questionWithChoices]: splits off the labelled choice
/// lines (A, B, ... in order) at the end of [question] and finds the one
/// [answer] names, by text or by whole line. Null when there are no such
/// lines or the answer names none of them.
({String question, List<String> choices, int correctIndex})? splitChoices(
  String question,
  String answer,
) {
  final lines = question.split('\n');
  final choices = <String>[];
  var first = lines.length;
  // Line 0 is never a choice, so the question keeps its stem
  for (var i = lines.length - 1; i >= 1; i--) {
    final match = _choiceLine.firstMatch(lines[i].trim());
    if (match == null) break;
    choices.insert(0, match.group(2)!.trim());
    first = i;
  }
  if (choices.length < kMinChoices || choices.length > kMaxChoices) {
    return null;
  }
  for (var i = 0; i < choices.length; i++) {
    final letter = _choiceLine.firstMatch(lines[first + i].trim())!.group(1)!;
    if (letter.toUpperCase() != choiceLetter(i)) return null;
  }
  final wanted = answer.trim().toLowerCase();
  final index = [
    for (var i = 0; i < choices.length; i++)
      if (choices[i].toLowerCase() == wanted ||
          lines[first + i].trim().toLowerCase() == wanted)
        i,
  ].firstOrNull;
  final stem = lines.sublist(0, first).join('\n').trim();
  if (index == null || stem.isEmpty) return null;
  return (question: stem, choices: choices, correctIndex: index);
}

bool sameChoices(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
