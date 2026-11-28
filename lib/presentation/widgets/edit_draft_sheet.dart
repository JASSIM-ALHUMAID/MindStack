import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/inbox.dart';
import '../../domain/choices.dart';
import '../../domain/models/draft_card.dart';
import '../../theme/app_theme.dart';
import '../save_feedback.dart';
import 'add_card_sheet.dart';
import 'common.dart';
import 'content_text.dart';
import 'sheet_scaffold.dart';

Future<void> showEditDraftSheet(BuildContext context, DraftCard draft) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SheetScaffold(
      child: draft.isMultipleChoice
          ? _EditChoiceDraft(draft: draft)
          : _EditDraftSheet(draft: draft),
    ),
  );
}

class _EditDraftSheet extends ConsumerWidget {
  final DraftCard draft;

  const _EditDraftSheet({required this.draft});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CardForm(
      title: 'Edit draft',
      pill: 'Draft',
      submitLabel: 'Save changes',
      initialQuestion: draft.question,
      initialAnswer: draft.answer,
      onSave: (question, answer) {
        final commands = ref.read(inboxCommandsProvider);
        return runSave(
          context,
          ref,
          () => commands.updateDraft(
            id: draft.id,
            question: question,
            answer: answer,
          ),
        );
      },
    );
  }
}

/// Edits a multiple-choice draft: the question, 2 to 4 choices and which
/// one is correct
class _EditChoiceDraft extends ConsumerStatefulWidget {
  final DraftCard draft;

  const _EditChoiceDraft({required this.draft});

  @override
  ConsumerState<_EditChoiceDraft> createState() => _EditChoiceDraftState();
}

class _EditChoiceDraftState extends ConsumerState<_EditChoiceDraft> {
  final _formKey = GlobalKey<FormState>();
  late final _question = TextEditingController(text: widget.draft.question);
  late final _choices = [
    for (final choice in widget.draft.choices)
      TextEditingController(text: choice),
  ];
  late int? _correct = widget.draft.correctIndex;
  bool _saving = false;

  @override
  void dispose() {
    _question.dispose();
    for (final choice in _choices) {
      choice.dispose();
    }
    super.dispose();
  }

  void _add() => setState(() => _choices.add(TextEditingController()));

  void _remove(int index) {
    setState(() {
      _choices.removeAt(index).dispose();
      final correct = _correct;
      if (correct == index) {
        _correct = null;
      } else if (correct != null && correct > index) {
        _correct = correct - 1;
      }
    });
  }

  Future<void> _save() async {
    final valid = _formKey.currentState!.validate();
    if (_saving || !valid || _correct == null) return;
    setState(() => _saving = true);
    final commands = ref.read(inboxCommandsProvider);
    final navigator = Navigator.of(context);
    final saved = await runSave(
      context,
      ref,
      () => commands.updateDraft(
        id: widget.draft.id,
        question: _question.text,
        answer: '',
        choices: [for (final choice in _choices) choice.text],
        correctIndex: _correct,
      ),
    );
    if (!mounted) return;
    if (saved) {
      navigator.pop();
    } else {
      setState(() => _saving = false);
    }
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
            const Row(
              children: [
                Text('Edit draft', style: kSerifTitle),
                Spacer(),
                PillLabel('Multiple choice'),
              ],
            ),
            const SizedBox(height: 16),
            _field(_question, label: 'Question', error: 'Enter a question'),
            const SizedBox(height: 16),
            const Text(
              'CHOICES · TAP THE CIRCLE OF THE RIGHT ONE',
              style: kMonoLabel,
            ),
            const SizedBox(height: 8),
            RadioGroup<int>(
              groupValue: _correct,
              onChanged: (index) => setState(() => _correct = index),
              child: Column(
                children: [
                  for (var i = 0; i < _choices.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Semantics(
                            label: 'Mark choice ${choiceLetter(i)} as correct',
                            child: Radio<int>(value: i),
                          ),
                          Expanded(
                            child: _field(
                              _choices[i],
                              label: 'Choice ${choiceLetter(i)}',
                              error: 'Enter choice ${choiceLetter(i)}',
                            ),
                          ),
                          if (_choices.length > kMinChoices)
                            IconButton(
                              tooltip: 'Remove choice ${choiceLetter(i)}',
                              onPressed: () => _remove(i),
                              icon: const Icon(LucideIcons.x, size: 18),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_correct == null)
              Text(
                'Mark the right choice',
                style: kBodySmall.copyWith(color: AppColors.danger),
              ),
            if (_choices.length < kMaxChoices)
              TextButton.icon(
                onPressed: _add,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Add choice'),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving || _correct == null ? null : _save,
                child: const Text('Save changes'),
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

  /// Follows the direction of what is typed in it, like the card form
  Widget _field(
    TextEditingController controller, {
    required String label,
    required String error,
  }) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextFormField(
        controller: controller,
        textDirection: textDirectionOf(value.text),
        decoration: InputDecoration(labelText: label),
        validator: (v) => (v == null || v.trim().isEmpty) ? error : null,
      ),
    );
  }
}
