import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/library.dart';
import '../../domain/models/course.dart';
import '../../domain/models/deck.dart';
import '../../route_names.dart';
import '../../theme/app_theme.dart';
import '../save_feedback.dart';
import 'content_text.dart';
import 'sheet_scaffold.dart';

/// Bottom sheet that adds an empty deck to [course] and returns it, or null
/// when closed without saving. With [openDeck] it then opens the deck in the
/// Deck Editor so the user can start adding cards. Same layout as Create
/// Course.
Future<Deck?> showCreateDeckSheet(
  BuildContext context,
  Course course, {
  bool openDeck = true,
}) {
  return showModalBottomSheet<Deck>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SheetScaffold(
      child: _CreateDeckSheet(course: course, openDeck: openDeck),
    ),
  );
}

class _CreateDeckSheet extends ConsumerStatefulWidget {
  final Course course;
  final bool openDeck;

  const _CreateDeckSheet({required this.course, required this.openDeck});

  @override
  ConsumerState<_CreateDeckSheet> createState() => _CreateDeckSheetState();
}

class _CreateDeckSheetState extends ConsumerState<_CreateDeckSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final commands = ref.read(libraryCommandsProvider);
    final router = widget.openDeck ? GoRouter.of(context) : null;
    final navigator = Navigator.of(context);
    String? deckId;
    final saved = await runSave(context, ref, () async {
      deckId = await commands.createDeck(
        courseId: widget.course.id,
        title: _titleController.text,
      );
    });
    if (!mounted) return;
    if (!saved) {
      setState(() => _saving = false);
      return;
    }
    navigator.pop(
      Deck(
        id: deckId!,
        courseId: widget.course.id,
        title: _titleController.text.trim(),
      ),
    );
    if (router == null) return;
    // Open the new deck so cards can be added right away. Fire-and-forget:
    // this sheet is closed, so nothing waits on the push.
    unawaited(router.push<void>(RouteNames.deckPath(deckId!)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'NEW DECK · ${isolateDirection(widget.course.title.toUpperCase())}',
              style: kMonoLabel,
            ),
            const SizedBox(height: 4),
            const Text('Create Deck', style: kSerifTitle),
            const SizedBox(height: 16),
            ValueListenableBuilder(
              valueListenable: _titleController,
              builder: (context, current, _) => TextFormField(
                controller: _titleController,
                textDirection: textDirectionOf(current.text),
                autofocus: true,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => unawaited(_save()),
                decoration: const InputDecoration(
                  labelText: 'Deck title',
                  hintText: 'e.g. State management',
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Enter a deck title'
                    : null,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save Deck'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
