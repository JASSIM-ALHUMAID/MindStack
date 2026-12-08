import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/cards.dart';
import '../../application/core_providers.dart';
import '../../application/library.dart';
import '../../application/review.dart';
import '../../application/services.dart';
import '../../application/tab.dart';
import '../../domain/choices.dart';
import '../../domain/failures.dart';
import '../../domain/mindstack_file.dart';
import '../../domain/models/deck.dart';
import '../../domain/models/flashcard.dart';
import '../../theme/app_theme.dart';
import '../save_feedback.dart';
import '../widgets/add_card_sheet.dart';
import '../widgets/async_value_view.dart';
import '../widgets/common.dart';
import '../widgets/confirm_delete_dialog.dart';
import '../widgets/content_text.dart';
import '../widgets/edit_card_sheet.dart';

class DeckEditorScreen extends ConsumerWidget {
  final String deckId;

  const DeckEditorScreen({super.key, required this.deckId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deck = ref.watch(deckProvider(deckId));
    final loaded = deck.valueOrNull;
    if (loaded != null) return _DeckEditor(deck: loaded);
    // Loading, failed, or the deck does not exist (any more), for example
    // because it was deleted or merged while this screen was open.
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        leading: IconButton(
          tooltip: 'Back to Library',
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
      ),
      body: AsyncValueView<Deck?>(
        value: deck,
        data: (_) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This deck no longer exists.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.pop(),
                child: const Text('Back to Library'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeckEditor extends ConsumerStatefulWidget {
  final Deck deck;

  const _DeckEditor({required this.deck});

  @override
  ConsumerState<_DeckEditor> createState() => _DeckEditorState();
}

class _DeckEditorState extends ConsumerState<_DeckEditor> {
  /// True while a merge flow is running, so a second one cannot start.
  bool _merging = false;
  bool _sharing = false;

  Future<void> _merge() async {
    if (_merging) return;
    setState(() => _merging = true);
    try {
      await _mergeDeck(context, ref, widget.deck);
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  Future<void> _shareDeck() async {
    if (_sharing) return;
    // Captured before awaiting: the widget may be gone when the export fails.
    final logger = ref.read(loggerProvider);
    final messenger = ScaffoldMessenger.of(context);
    final sharer = ref.read(deckSharerProvider);
    final cards =
        ref.read(deckCardsProvider(widget.deck.id)).valueOrNull ??
        const <Flashcard>[];
    if (cards.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a card before sharing this deck.')),
        );
      }
      return;
    }
    setState(() => _sharing = true);
    try {
      final file = MindstackFile(
        deckTitle: widget.deck.title,
        cards: [
          for (final card in cards)
            MindstackCard(
              // The file has no choice fields, so they go into the question
              question: card.isMultipleChoice
                  ? questionWithChoices(card.question, card.choices)
                  : card.question,
              answer: card.answer,
              source: card.source,
            ),
        ],
      );
      await sharer.share(file, fileName: _safeFileName(widget.deck.title));
    } on Object catch (error, stack) {
      logger.error('Deck export failed', error, stack);
      messenger.showSnackBar(
        SnackBar(
          content: Text(unexpectedFailureMessage(error, kShareFailureMessage)),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              if (mounted) unawaited(_shareDeck());
            },
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    final deckId = deck.id;
    final cardsValue = ref.watch(deckCardsProvider(deckId));
    final cards = cardsValue.valueOrNull ?? const <Flashcard>[];
    final now = ref.read(clockProvider).now();
    final reviewable = cards.where((c) => !c.dueAt.isAfter(now)).length;
    final newCount = cards.where((c) => c.isNew).length;

    final titleStyle = kSerifTitle.copyWith(fontSize: 22);
    // The two-line title grows with the text scale; the bar grows with it so
    // large text is not cut off. Each line stays on one line (with an
    // ellipsis); screen readers still get the whole title.
    final scaler = MediaQuery.textScalerOf(context);
    final titleHeight =
        scaler.scale(kMonoLabel.fontSize!) * kMonoLabel.height! +
        scaler.scale(titleStyle.fontSize!) * titleStyle.height!;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        toolbarHeight: math.max(kToolbarHeight, titleHeight + 12),
        leading: IconButton(
          tooltip: 'Back to Library',
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${cards.length} ${cards.length == 1 ? 'CARD' : 'CARDS'}',
              style: kMonoLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            ContentText(
              deck.title,
              style: titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          FilledButton.icon(
            onPressed: () => unawaited(showAddCardSheet(context, deckId)),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Card'),
          ),
          PopupMenuButton<_DeckAction>(
            tooltip: 'More deck actions',
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: (action) {
              switch (action) {
                case _DeckAction.merge:
                  // The menu callback is synchronous; the merge flow reports
                  // its own outcome through the sheet and snackbars.
                  unawaited(_merge());
                case _DeckAction.share:
                  unawaited(_shareDeck());
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _DeckAction.merge,
                enabled: !_merging,
                child: const ListTile(
                  leading: Icon(LucideIcons.merge),
                  title: Text('Merge into another deck'),
                ),
              ),
              PopupMenuItem(
                value: _DeckAction.share,
                enabled: !_sharing,
                child: const ListTile(
                  leading: Icon(LucideIcons.share),
                  title: Text('Share deck'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: AsyncValueView<List<Flashcard>>(
        value: cardsValue,
        data: (cards) => cards.isEmpty
            ? const Center(child: Text('No cards yet. Tap + Card to add one.'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: cards.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) =>
                    _CardTile(number: i + 1, card: cards[i]),
              ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SoftCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    // min: the bottom bar slot allows the full screen height,
                    // so a max-size Column would push the card list off screen.
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('DECK BALANCE', style: kMonoLabel),
                      Text('$reviewable reviewable · $newCount new'),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: cards.isEmpty
                      ? null
                      : () {
                          // Loads the queue in the background; the Review tab
                          // shows its own loading and error states.
                          unawaited(
                            ref.read(reviewProvider.notifier).startDeck(deckId),
                          );
                          ref.read(tabIndexProvider.notifier).set(2);
                          context.pop();
                        },
                  child: const Text('Study'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown when the deck could not be shared; the error itself is only logged.
const String kShareFailureMessage =
    "Couldn't share this deck. Please try again.";

String _safeFileName(String title) {
  final name = title.trim().replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '');
  return (name.isEmpty ? 'mindstack-deck' : name).replaceAll(' ', '_');
}

enum _DeckAction { merge, share }

/// Merge flow: pick the target deck in a bottom sheet, confirm in a dialog,
/// then move the cards, remove this deck and return to Library.
Future<void> _mergeDeck(BuildContext context, WidgetRef ref, Deck deck) async {
  final others = [
    for (final d in ref.read(decksProvider).valueOrNull ?? const <Deck>[])
      if (d.id != deck.id) d,
  ];
  final target = await showModalBottomSheet<Deck>(
    context: context,
    backgroundColor: AppColors.card,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('Merge into', style: kSerifSection),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'All cards from "${isolateDirection(deck.title)}" move to the '
              'deck you pick.',
              style: const TextStyle(color: AppColors.muted),
            ),
          ),
          for (final d in others)
            ListTile(
              title: ContentText(d.title),
              onTap: () => Navigator.pop(sheetContext, d),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Cancel'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  if (target == null || !context.mounted) return;

  final count = ref.read(deckCardsProvider(deck.id)).valueOrNull?.length ?? 0;
  final from = isolateDirection(deck.title);
  final into = isolateDirection(target.title);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Merge decks?'),
      content: Text(
        'Move $count cards from "$from" into "$into". '
        '"$from" will be removed. Review history is kept.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Merge'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final commands = ref.read(libraryCommandsProvider);
  // The merge removes this deck, which replaces the editor with its
  // "no longer exists" state and unmounts [context]; leave through the router.
  final router = GoRouter.of(context);
  final saved = await runSave(
    context,
    ref,
    () => commands.mergeDecks(fromId: deck.id, toId: target.id),
    success: 'Merged "$from" into "$into"',
  );
  if (saved) router.pop();
}

class _CardTile extends ConsumerStatefulWidget {
  final int number;
  final Flashcard card;

  const _CardTile({required this.number, required this.card});

  @override
  ConsumerState<_CardTile> createState() => _CardTileState();
}

class _CardTileState extends ConsumerState<_CardTile> {
  bool _deleting = false;

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete card?',
      what:
          '"${isolateDirection(widget.card.question)}" and its review history '
          'will be removed.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final commands = ref.read(cardCommandsProvider);
    // Captured now: the Undo tap arrives after this tile has left the list.
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(loggerProvider);
    DeletedCard? deleted;
    final ok = await runSaveWith(
      messenger,
      logger,
      () async => deleted = await commands.deleteCard(widget.card.id),
    );
    // On success the tile leaves the list; on failure let the user retry.
    if (!ok) {
      if (mounted) setState(() => _deleting = false);
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Card deleted'),
        // Flutter keeps a SnackBar with an action open until tapped.
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(
            runSaveWith(
              messenger,
              logger,
              () => commands.restoreCard(deleted!),
              success: 'Card restored',
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final number = widget.number;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('#${number.toString().padLeft(2, '0')}', style: kMonoLabel),
              const Spacer(),
              PillLabel(card.isNew ? 'NEW' : '${card.intervalDays}D INTERVAL'),
            ],
          ),
          const SizedBox(height: 6),
          ContentText(card.question, style: kSerifTitle.copyWith(fontSize: 18)),
          const SizedBox(height: 4),
          ContentText(
            card.answer,
            style: const TextStyle(color: AppColors.ink),
          ),
          const Divider(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'MASTERY: ${(card.mastery * 100).round()}%',
                    style: kMonoLabel,
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: _deleting
                        ? null
                        : () => unawaited(showEditCardSheet(context, card)),
                    child: const Text('Edit'),
                  ),
                  TextButton(
                    onPressed: _deleting ? null : _delete,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.danger,
                    ),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
