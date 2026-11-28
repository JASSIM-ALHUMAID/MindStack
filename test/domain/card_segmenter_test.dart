import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/domain/card_segmenter.dart';
import 'package:mindstack/domain/text_recognizer.dart';

List<CardSegment> segment(String text) =>
    const CardSegmenter().segment([RecognizedBlock(text)]);

void main() {
  group('labelled pairs', () {
    test('one Q/A pair on two lines', () {
      expect(
        segment('Q: What is the powerhouse of the cell?\nA: The mitochondria'),
        const [
          CardSegment(
            question: 'What is the powerhouse of the cell?',
            answer: 'The mitochondria',
          ),
        ],
      );
    });

    test('a wrapped question and answer keep their words', () {
      expect(
        segment(
          'Q: What are the two stages\nof photosynthesis?\n'
          'A: Light reactions\nand the Calvin cycle',
        ),
        const [
          CardSegment(
            question: 'What are the two stages of photosynthesis?',
            answer: 'Light reactions\nand the Calvin cycle',
          ),
        ],
      );
    });

    test('several pairs in one block stay in order', () {
      expect(
        segment('Q: What is X?\nA: Y\nQ: What is Z?\nA: W'),
        const [
          CardSegment(question: 'What is X?', answer: 'Y'),
          CardSegment(question: 'What is Z?', answer: 'W'),
        ],
      );
    });

    test('spelled-out labels are case-insensitive', () {
      expect(
        segment('question: What is X?\nanswer: Y'),
        const [CardSegment(question: 'What is X?', answer: 'Y')],
      );
    });

    test('a question label with no answer is dropped', () {
      expect(segment('Q: What is X?'), isEmpty);
    });

    test('an answer label with no question is dropped', () {
      expect(segment('A: Y'), isEmpty);
    });

    test('a dotted Q label is accepted', () {
      expect(
        segment('Q. What is X?\nA: Y'),
        const [CardSegment(question: 'What is X?', answer: 'Y')],
      );
    });

    test('an Ans label is accepted in any case', () {
      expect(segment('Q: What is X?\nAns: Y\nQ: What is Z?\nans: W'), const [
        CardSegment(question: 'What is X?', answer: 'Y'),
        CardSegment(question: 'What is Z?', answer: 'W'),
      ]);
    });

    test('an Ans label resolves an MCQ letter', () {
      expect(
        segment('Which is a language?\nA. HTML\nB. Python\nAns: B'),
        const [
          CardSegment(
            question: 'Which is a language?',
            answer: 'Python',
            choices: ['HTML', 'Python'],
            correctIndex: 1,
          ),
        ],
      );
    });

    test('multiple-choice options are not an answer', () {
      expect(
        segment('Q. Which is correct?\nA. First option\nB. Second option'),
        isEmpty,
      );
    });

    test('unlabelled multiple-choice options are not an answer', () {
      expect(
        segment(
          'Which of the following is a programming language?\n'
          'A. Python\nB. HTML\nC. CSS',
        ),
        isEmpty,
      );
    });

    test('a labelled MCQ question keeps its choices apart', () {
      expect(
        segment('Q: Which is correct?\nA. First\nB. Second\nAnswer: B'),
        const [
          CardSegment(
            question: 'Which is correct?',
            answer: 'Second',
            choices: ['First', 'Second'],
            correctIndex: 1,
          ),
        ],
      );
    });

    test('an MCQ answer letter marks the chosen choice', () {
      expect(
        segment(
          'Which of the following is a programming language?\n'
          'A. HTML\nB. Python\nC. CSS\nAnswer: B',
        ),
        const [
          CardSegment(
            question: 'Which of the following is a programming language?',
            answer: 'Python',
            choices: ['HTML', 'Python', 'CSS'],
            correctIndex: 1,
          ),
        ],
      );
    });

    test('a four-choice MCQ marks the last choice', () {
      expect(
        segment('Which number is even?\nA. 3\nB. 5\nC. 7\nD. 8\nanswer: d'),
        const [
          CardSegment(
            question: 'Which number is even?',
            answer: '8',
            choices: ['3', '5', '7', '8'],
            correctIndex: 3,
          ),
        ],
      );
    });

    test('MCQ choices can cross block boundaries', () {
      expect(
        const CardSegmenter().segment(const [
          RecognizedBlock('Which is a markup language?'),
          RecognizedBlock('A. HTML'),
          RecognizedBlock('B. Python'),
          RecognizedBlock('Answer: A'),
        ]),
        const [
          CardSegment(
            question: 'Which is a markup language?',
            answer: 'HTML',
            choices: ['HTML', 'Python'],
            correctIndex: 0,
          ),
        ],
      );
    });

    test('lowercase and bracketed choices are marked too', () {
      expect(
        segment('Which is a markup language?\na) HTML\n(b) Python\nAnswer: b'),
        const [
          CardSegment(
            question: 'Which is a markup language?',
            answer: 'Python',
            choices: ['HTML', 'Python'],
            correctIndex: 1,
          ),
        ],
      );
    });

    test('an answer giving the choice text or line marks it', () {
      expect(
        segment(
          'Which is a markup language?\nA. HTML\nB. Python\nAnswer: html\n'
          'Which is a language?\nA. HTML\nB. Python\nAnswer: B. Python',
        ),
        const [
          CardSegment(
            question: 'Which is a markup language?',
            answer: 'HTML',
            choices: ['HTML', 'Python'],
            correctIndex: 0,
          ),
          CardSegment(
            question: 'Which is a language?',
            answer: 'Python',
            choices: ['HTML', 'Python'],
            correctIndex: 1,
          ),
        ],
      );
    });

    test('an answer that names no choice keeps them in the question', () {
      expect(
        segment(
          'Which is a markup language?\n'
          'A. HTML\nB. Python\nAnswer: E',
        ),
        const [
          CardSegment(
            question: 'Which is a markup language?\nA. HTML\nB. Python',
            answer: 'E',
          ),
        ],
      );
    });
  });

  group('camera noise', () {
    test('app chrome after a labelled question is dropped', () {
      expect(
        segment(
          'Q: What is working memory?\ne Discord\n'
          'Q Find tools and com mands CtrleK\n'
          'A: A small store of information',
        ),
        const [
          CardSegment(
            question: 'What is working memory?',
            answer: 'A small store of information',
          ),
        ],
      );
    });

    test('an MCQ ends when its answer names a choice', () {
      expect(
        segment(
          'Which of these is a markup language?\na) HTML\nb) Python\n'
          'Answer: a\nNoise and a pair',
        ),
        const [
          CardSegment(
            question: 'Which of these is a markup language?',
            answer: 'HTML',
            choices: ['HTML', 'Python'],
            correctIndex: 0,
          ),
        ],
      );
    });

    test('a command search line never joins an answer', () {
      expect(
        segment(
          'Q: What is the powerhouse of the cell?\nA: The mitochondria\n'
          'a Find tool',
        ),
        const [
          CardSegment(
            question: 'What is the powerhouse of the cell?',
            answer: 'The mitochondria',
          ),
        ],
      );
    });

    test('lone shortcuts and app names are dropped', () {
      expect(
        segment(
          'What is a stack?\nA last-in first-out list\nCtrl+K\n⌘K\nSlack\n'
          'Microsoft Teams',
        ),
        const [
          CardSegment(
            question: 'What is a stack?',
            answer: 'A last-in first-out list',
          ),
        ],
      );
    });

    test('a shortcut inside a sentence is kept', () {
      expect(
        segment('Q: How do you copy?\nA: Press Ctrl+C to copy text'),
        const [
          CardSegment(
            question: 'How do you copy?',
            answer: 'Press Ctrl+C to copy text',
          ),
        ],
      );
    });

    test('a labelled shortcut answer is kept', () {
      expect(
        segment('Q: How do you copy?\nA: Ctrl+C'),
        const [
          CardSegment(question: 'How do you copy?', answer: 'Ctrl+C'),
        ],
      );
    });

    test('a shortcut right under a question is its answer', () {
      expect(
        segment('How do you copy?\nCtrl+C'),
        const [
          CardSegment(question: 'How do you copy?', answer: 'Ctrl+C'),
        ],
      );
    });

    test('a shortcut on the line after the answer label is kept', () {
      expect(
        segment('Q: How do you copy?\nA:\nCtrl+C'),
        const [
          CardSegment(question: 'How do you copy?', answer: 'Ctrl+C'),
        ],
      );
    });

    test('an app name right under a question is its answer', () {
      expect(
        segment('Which app do we chat in?\nSlack'),
        const [
          CardSegment(question: 'Which app do we chat in?', answer: 'Slack'),
        ],
      );
    });

    test('a labelled app name answer is kept', () {
      expect(
        segment('Q: Which app?\nA: Slack'),
        const [
          CardSegment(question: 'Which app?', answer: 'Slack'),
        ],
      );
    });

    test('a sentence that mentions find tools is kept', () {
      expect(
        segment('Q: What is a toolbox?\nA: A place to find tools'),
        const [
          CardSegment(question: 'What is a toolbox?', answer: 'A place to find tools'),
        ],
      );
    });

    test('a question that mentions find tools is kept', () {
      expect(
        segment('Q: How do you find tools in Linux?\nA: which'),
        const [
          CardSegment(question: 'How do you find tools in Linux?', answer: 'which'),
        ],
      );
    });

    test('a labelled answer replaces chrome under its question', () {
      expect(
        segment('Which tool do we use?\nSlack\nA: Git'),
        const [
          CardSegment(question: 'Which tool do we use?', answer: 'Git'),
        ],
      );
    });

    test('chrome around choices leaves them intact', () {
      expect(
        segment('Which is a markup language?\nSlack\nA. HTML\nCtrl+K\nB. Python\nZoom\nAnswer: A'),
        const [
          CardSegment(question: 'Which is a markup language?', answer: 'HTML', choices: ['HTML', 'Python'], correctIndex: 0),
        ],
      );
    });

    test('app names can be choices', () {
      expect(
        segment('Which is an email app?\nA. Slack\nB. Outlook\nC. Zoom\nAnswer: B'),
        const [
          CardSegment(question: 'Which is an email app?', answer: 'Outlook', choices: ['Slack', 'Outlook', 'Zoom'], correctIndex: 1),
        ],
      );
    });

    test('chrome under a question still leaves it open', () {
      expect(
        const CardSegmenter().endsWithOpenQuestion(const [
          RecognizedBlock('Which tool do we use?\nSlack'),
        ]),
        isTrue,
      );
    });

    test('a bulleted list of app names is kept', () {
      expect(
        segment('Which apps do we use?\n- Slack\n- Zoom\n1. Discord'),
        const [
          CardSegment(
            question: 'Which apps do we use?',
            answer: 'Slack\nZoom\nDiscord',
          ),
        ],
      );
    });

    test('a sentence that starts like a search box is kept', () {
      expect(
        segment(
          'What does grep do?\nFind tools match text in files\n'
          'Type a command to run it',
        ),
        const [
          CardSegment(
            question: 'What does grep do?',
            answer:
                'Find tools match text in files\nType a command to run it',
          ),
        ],
      );
    });

    test('search boxes are dropped', () {
      for (final box in [
        'Find tools',
        'Find tools and commands Ctrl+K',
        'Q Find tools and com mands CtrleK',
        'Search commands ⌘K',
        'Type a command or search…',
      ]) {
        expect(
          segment('What is a stack?\nA list\n$box'),
          const [CardSegment(question: 'What is a stack?', answer: 'A list')],
          reason: box,
        );
      }
    });

    test('a question still wraps until its question mark', () {
      expect(
        segment(
          'Q: What are the two stages\nof photosynthesis?\nextra\nA: Two',
        ),
        const [
          CardSegment(
            question: 'What are the two stages of photosynthesis?',
            answer: 'Two',
          ),
        ],
      );
    });
  });

  group('question lines', () {
    test('a question line followed by a paragraph', () {
      expect(
        segment('What is osmosis?\nThe movement of water across a membrane.'),
        const [
          CardSegment(
            question: 'What is osmosis?',
            answer: 'The movement of water across a membrane.',
          ),
        ],
      );
    });

    test('bullets are stripped from the answer', () {
      expect(
        segment(
          'What are the three types of memory?\n'
          '• Sensory\n• Working\n• Long-term',
        ),
        const [
          CardSegment(
            question: 'What are the three types of memory?',
            answer: 'Sensory\nWorking\nLong-term',
          ),
        ],
      );
    });

    test('numbered steps are stripped from the answer', () {
      expect(
        segment('What are the steps?\n1. First\n2. Second'),
        const [
          CardSegment(question: 'What are the steps?', answer: 'First\nSecond'),
        ],
      );
    });

    test('an unanswered question line is dropped', () {
      expect(segment('What is osmosis?'), isEmpty);
    });

    test('a one-word question is dropped as noise', () {
      expect(segment('Why?\nBecause.'), isEmpty);
    });

    test('two question lines make two cards', () {
      expect(
        segment('What is X?\nY\nWhat is Z?\nW'),
        const [
          CardSegment(question: 'What is X?', answer: 'Y'),
          CardSegment(question: 'What is Z?', answer: 'W'),
        ],
      );
    });

    test('a question mark inside a labelled answer stays in the answer', () {
      expect(
        segment(
          'Q: What are the causes of inflation?\n'
          'A: Demand-pull inflation.\n'
          'Is cost-push inflation a cause?\n'
          'Yes.',
        ),
        const [
          CardSegment(
            question: 'What are the causes of inflation?',
            answer:
                'Demand-pull inflation.\n'
                'Is cost-push inflation a cause?\n'
                'Yes.',
          ),
        ],
      );
    });

    test('a question mark inside an unlabelled answer stays in the answer', () {
      expect(
        segment(
          'What is the Socratic method?\n'
          'A method of inquiry. Does it work?',
        ),
        const [
          CardSegment(
            question: 'What is the Socratic method?',
            answer: 'A method of inquiry. Does it work?',
          ),
        ],
      );
      expect(
        segment('What is a permalink?\nSee https://example.com?'),
        const [
          CardSegment(
            question: 'What is a permalink?',
            answer: 'See https://example.com?',
          ),
        ],
      );
    });
  });

  group('blocks, noise and normalisation', () {
    test('empty input yields no cards', () {
      expect(const CardSegmenter().segment(const []), isEmpty);
      expect(segment(''), isEmpty);
    });

    test('blocks are read in order and an answer can cross a block', () {
      expect(
        const CardSegmenter().segment(const [
          RecognizedBlock('What is X?\nFirst line.'),
          RecognizedBlock('Second line.'),
        ]),
        const [
          CardSegment(
            question: 'What is X?',
            answer: 'First line.\nSecond line.',
          ),
        ],
      );
    });

    test('noise without a prompt yields no cards', () {
      expect(segment('12\nPage 3 of 20\n3 / 20\n•••\nChapter 4: Memory'), isEmpty);
    });

    test('page furniture never becomes an answer', () {
      const footers = [
        '12',
        '12.',
        '12)',
        'Page 3 of 20',
        'Slide 4',
        'Slide 4 of 20',
        '3 / 20',
        'p. 3',
        '- 12 -',
      ];
      for (final footer in footers) {
        expect(segment('What is osmosis?\n$footer'), isEmpty, reason: footer);
      }
      expect(
        segment('What is osmosis?\nThe movement of water.\nSlide 4'),
        const [
          CardSegment(
            question: 'What is osmosis?',
            answer: 'The movement of water.',
          ),
        ],
      );
    });

    test('tabs, CRLF and repeated spaces are normalised', () {
      expect(
        segment('Q:   What   is\tX?\r\nA:\tY'),
        const [CardSegment(question: 'What is X?', answer: 'Y')],
      );
    });

    test('duplicate pairs are kept once', () {
      expect(
        segment('Q: X?\nA: Y\nQ: X?\nA: Y'),
        const [CardSegment(question: 'X?', answer: 'Y')],
      );
    });
  });

  group('line and page checks', () {
    const segmenter = CardSegmenter();

    test('card lines are labels, choices and questions', () {
      for (final line in [
        'Q: What is X?',
        'Answer: B',
        'Ans: Y',
        'b) Python',
        '• What are the three types of memory?',
      ]) {
        expect(segmenter.isCardLine(line), isTrue, reason: line);
      }
      for (final line in ['SWE 463 · Lecture 4', 'Chapter 4: Memory', '12']) {
        expect(segmenter.isCardLine(line), isFalse, reason: line);
      }
    });

    test('answer lines need an answer label', () {
      expect(segmenter.isAnswerLine('A: The mitochondria'), isTrue);
      expect(segmenter.isAnswerLine('Ans: B'), isTrue);
      expect(segmenter.isAnswerLine('A. HTML'), isFalse);
      expect(segmenter.isAnswerLine('Answers vary'), isFalse);
    });

    List<RecognizedBlock> blocks(String text) => [RecognizedBlock(text)];

    test('an unanswered question is open', () {
      expect(
        segmenter.endsWithOpenQuestion(blocks('Recap\nQ: What is X?\n12')),
        isTrue,
      );
      expect(
        segmenter.endsWithOpenQuestion(blocks('What are the three types?')),
        isTrue,
      );
      expect(
        segmenter.endsWithOpenQuestion(
          blocks('Which is a language?\nA. HTML\nB. Python'),
        ),
        isTrue,
      );
    });

    test('an answered question or plain text is not open', () {
      expect(
        segmenter.endsWithOpenQuestion(blocks('Q: What is X?\nA: Y')),
        isFalse,
      );
      expect(
        segmenter.endsWithOpenQuestion(blocks('What is X?\n• Y\n• Z')),
        isFalse,
      );
      expect(
        segmenter.endsWithOpenQuestion(blocks('Chapter 4: Memory')),
        isFalse,
      );
    });
  });
}
