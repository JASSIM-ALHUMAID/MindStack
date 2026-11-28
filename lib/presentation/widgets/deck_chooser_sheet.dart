import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/library.dart';
import '../../domain/models/course.dart';
import '../../domain/models/deck.dart';
import '../../theme/app_theme.dart';
import 'content_text.dart';

/// What the user picked in the deck chooser
sealed class DeckChoice {
  const DeckChoice();
}

final class ExistingDeck extends DeckChoice {
  const ExistingDeck(this.deck);

  final Deck deck;
}

/// Create a deck in [course] first
final class NewDeckIn extends DeckChoice {
  const NewDeckIn(this.course);

  final Course course;
}

/// Create a course, then a deck in it
final class NewCourse extends DeckChoice {
  const NewCourse();
}

/// Lets the user pick a deck, filtered by course, or ask for a new deck or
/// course. Null when the sheet is closed.
Future<DeckChoice?> showDeckChooserSheet(BuildContext context) {
  return showModalBottomSheet<DeckChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    builder: (_) => const _DeckChooser(),
  );
}

class _DeckChooser extends ConsumerStatefulWidget {
  const _DeckChooser();

  @override
  ConsumerState<_DeckChooser> createState() => _DeckChooserState();
}

class _DeckChooserState extends ConsumerState<_DeckChooser> {
  /// Null shows every course
  String? _courseId;

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];
    final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
    final titles = {for (final c in courses) c.id: c.title};
    final course = courses.where((c) => c.id == _courseId).firstOrNull;
    final shown = [
      for (final deck in decks)
        if (course == null || deck.courseId == course.id) deck,
    ];

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('Choose deck', style: kSerifSection),
              ),
              if (courses.length > 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('All courses'),
                        selected: course == null,
                        onSelected: (_) => setState(() => _courseId = null),
                      ),
                      for (final c in courses)
                        ChoiceChip(
                          label: ContentText(c.title),
                          selected: c.id == course?.id,
                          onSelected: (_) => setState(() => _courseId = c.id),
                        ),
                    ],
                  ),
                ),
              for (final deck in shown)
                ListTile(
                  title: ContentText(deck.title),
                  subtitle: course == null && courses.length > 1
                      ? ContentText(titles[deck.courseId] ?? '')
                      : null,
                  onTap: () => Navigator.pop(context, ExistingDeck(deck)),
                ),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Text(
                    'No decks here yet. Create one below.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              const Divider(),
              if (course != null || courses.length == 1)
                ListTile(
                  leading: const Icon(LucideIcons.plus),
                  title: Text(
                    'New deck in ${isolateDirection((course ?? courses.single).title)}',
                  ),
                  onTap: () => Navigator.pop(
                    context,
                    NewDeckIn(course ?? courses.single),
                  ),
                ),
              ListTile(
                leading: const Icon(LucideIcons.folderPlus),
                title: const Text('New course'),
                onTap: () => Navigator.pop(context, const NewCourse()),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
