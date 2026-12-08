import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/deck_import.dart';
import '../../application/image_import.dart';
import '../../application/import_activity.dart';
import '../../application/import_batch.dart';
import '../../application/inbox.dart';
import '../../application/library.dart';
import '../../application/pdf_import.dart';
import '../../application/services.dart';
import '../../domain/enums.dart';
import '../../domain/mindstack_file.dart';
import '../../domain/models/deck.dart';
import '../../domain/models/draft_card.dart';
import '../../theme/app_theme.dart';
import '../save_feedback.dart';
import '../widgets/async_value_view.dart';
import '../widgets/choice_list.dart';
import '../widgets/common.dart';
import '../widgets/content_text.dart';
import '../widgets/create_course_sheet.dart';
import '../widgets/create_deck_sheet.dart';
import '../widgets/deck_chooser_sheet.dart';
import '../widgets/edit_draft_sheet.dart';

class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<DraftCard>>(
      value: ref.watch(draftsProvider),
      data: (drafts) => _InboxContent(drafts: drafts),
    );
  }
}

class _InboxContent extends ConsumerStatefulWidget {
  final List<DraftCard> drafts;

  const _InboxContent({required this.drafts});

  @override
  ConsumerState<_InboxContent> createState() => _InboxContentState();
}

class _InboxContentState extends ConsumerState<_InboxContent> {
  /// True while CLEAR or "Save selected" is writing, so neither can be
  /// started twice.
  bool _busy = false;

  /// Swiped drafts, hidden at once: a dismissed tile must leave the tree
  /// before the database stream catches up.
  final _hidden = <String>{};

  @override
  void didUpdateWidget(_InboxContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Once a deletion is stored the id is gone; forget it so Undo shows it.
    _hidden.retainWhere((id) => widget.drafts.any((d) => d.id == id));
  }

  Future<void> _deleteDraft(DraftCard draft) async {
    setState(() => _hidden.add(draft.id));
    final commands = ref.read(inboxCommandsProvider);
    // Captured now: Undo is tapped after this screen may have rebuilt.
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(loggerProvider);
    final ok = await runSaveWith(
      messenger,
      logger,
      () => commands.deleteDraft(draft.id),
    );
    if (!ok) {
      if (mounted) setState(() => _hidden.remove(draft.id));
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Draft deleted'),
        // Flutter keeps a SnackBar with an action open until tapped.
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(
            runSaveWith(messenger, logger, () => commands.restoreDraft(draft)),
          ),
        ),
      ),
    );
  }

  /// "Discard these": removes every draft left from the last import, with
  /// Undo
  Future<void> _discardBatch(List<DraftCard> batch) async {
    setState(() => _busy = true);
    final commands = ref.read(inboxCommandsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(loggerProvider);
    final ok = await runSaveWith(
      messenger,
      logger,
      () => commands.discardDrafts(batch),
    );
    if (mounted) setState(() => _busy = false);
    if (!ok) return;
    final n = batch.length;
    // The "imported" toast for this batch is out of date; show Undo now
    // rather than after it.
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text('$n ${n == 1 ? 'draft' : 'drafts'} discarded'),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(
            runSaveWith(messenger, logger, () => commands.restoreDrafts(batch)),
          ),
        ),
      ),
    );
  }

  Future<void> _importPdf(
    Future<PdfImportResult> Function(PdfImportNotifier) run,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(pdfImportProvider.notifier);
    final result = await run(notifier);
    if (!mounted) return;
    switch (result) {
      case PdfImportSucceeded(:final count, :final failedPages):
        _reportPdf(messenger, count, failedPages);
      case PdfImportStopped(:final count, :final pagesRead, :final pageCount):
        await _keepOrDiscard(
          messenger,
          count: count,
          readSoFar: 'the first $pagesRead of $pageCount pages',
          keep: notifier.keepPartial,
          discard: notifier.discardPartial,
        );
      case PdfImportCancelled() || PdfImportRefused():
        break;
    }
  }

  void _reportPdf(
    ScaffoldMessengerState messenger,
    int count,
    int failedPages,
  ) {
    final suffix = failedPages == 0
        ? ''
        : " · $failedPages ${failedPages == 1 ? 'page' : 'pages'} couldn't be read";
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$count ${count == 1 ? 'draft' : 'drafts'} imported$suffix',
        ),
      ),
    );
  }

  /// After a cancel: asks whether to keep the [count] drafts found in
  /// [readSoFar], then calls [keep] or [discard]
  Future<void> _keepOrDiscard(
    ScaffoldMessengerState messenger, {
    required int count,
    required String readSoFar,
    required Future<int> Function() keep,
    required void Function() discard,
  }) async {
    final n = count;
    final kept = await showDialog<bool>(
      context: context,
      // A stray tap outside must not throw the drafts away
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keep the drafts found so far?'),
        content: Text(
          '$n ${n == 1 ? 'draft was' : 'drafts were'} found in $readSoFar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keep'),
          ),
        ],
      ),
    );
    if (kept != true || !mounted) {
      discard();
      return;
    }
    var added = 0;
    final saved = await runSave(context, ref, () async {
      added = await keep();
    });
    if (saved) _reportPdf(messenger, added, 0);
  }

  Future<void> _import(
    Future<MindstackFile?> Function(DeckImportNotifier) run,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final deck = await run(ref.read(deckImportProvider.notifier));
    if (deck == null) return;
    final n = deck.cards.length;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$n ${n == 1 ? 'draft' : 'drafts'} imported from ${isolateDirection(deck.deckTitle)}',
        ),
      ),
    );
  }

  void _reportImport(
    ScaffoldMessengerState messenger,
    ImageImportResult result,
  ) {
    if (result is! ImageImportSucceeded) return;
    final count = result.count;
    final skipped = result.skipped;
    final suffix = skipped == 0
        ? ''
        : ' · $skipped ${skipped == 1 ? 'image' : 'images'} had no cards';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$count ${count == 1 ? 'draft' : 'drafts'} imported$suffix',
        ),
      ),
    );
  }

  Future<void> _importImages(ImageImportKind kind) =>
      _runImageImport((n) => n.import(kind));

  Future<void> _retryImages() => _runImageImport((n) => n.retry());

  Future<void> _runImageImport(
    Future<ImageImportResult> Function(ImageImportNotifier) run,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(imageImportProvider.notifier);
    final result = await run(notifier);
    if (!mounted) return;
    if (result case ImageImportStopped(
      :final count,
      :final imagesRead,
      :final imageCount,
    )) {
      await _keepOrDiscard(
        messenger,
        count: count,
        readSoFar: 'the first $imagesRead of $imageCount images',
        keep: notifier.keepPartial,
        discard: notifier.discardPartial,
      );
      return;
    }
    _reportImport(messenger, result);
  }

  Future<void> _openSettings() async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await ref.read(imageImportProvider.notifier).openSettings();
    if (opened || !mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "Couldn't open settings. Open Settings → Apps → MindStack to change access.",
        ),
      ),
    );
  }

  Future<void> _clear() async {
    setState(() => _busy = true);
    final commands = ref.read(inboxCommandsProvider);
    await runSave(context, ref, commands.clear);
    if (mounted) setState(() => _busy = false);
  }

  /// Picks or creates the deck, then saves the ticked drafts into it. The
  /// create sheets show their own errors and stay open for another try.
  Future<void> _chooseDeck() async {
    final choice = await showDeckChooserSheet(context);
    if (choice == null || !mounted) return;
    final deck = switch (choice) {
      ExistingDeck(:final deck) => deck,
      NewDeckIn(:final course) => await showCreateDeckSheet(
        context,
        course,
        openDeck: false,
      ),
      NewCourse() => await _newCourseAndDeck(),
    };
    if (deck == null || !mounted) return;
    setState(() => _busy = true);
    final commands = ref.read(inboxCommandsProvider);
    final messenger = ScaffoldMessenger.of(context);
    int? count;
    final saved = await runSave(context, ref, () async {
      count = await commands.saveSelectedTo(deck.id);
    });
    if (saved) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '$count cards saved to ${isolateDirection(deck.title)}',
          ),
        ),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<Deck?> _newCourseAndDeck() async {
    final course = await showCreateCourseSheet(context);
    if (course == null || !mounted) return null;
    return showCreateDeckSheet(context, course, openDeck: false);
  }

  @override
  Widget build(BuildContext context) {
    final drafts = [
      for (final d in widget.drafts)
        if (!_hidden.contains(d.id)) d,
    ];
    final selectedCount = drafts.where((d) => d.selected).length;
    final importState = ref.watch(deckImportProvider);
    final imageState = ref.watch(imageImportProvider);
    final pdfState = ref.watch(pdfImportProvider);
    final activity = ref.watch(inboxActivityProvider);
    // One import at a time: while any runs, the other sources wait.
    final importing = activity is InboxImporting;
    final lastImport = ref.watch(lastImportProvider);
    final batch = lastImport?.remainingIn(drafts) ?? const <DraftCard>[];
    // Watched so the decks are loaded by the time the deck chooser opens; the
    // save button stays disabled until they are.
    final decksReady = ref.watch(decksProvider).hasValue;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        ScreenHeader(
          eyebrow: 'OCR QUEUE · ${drafts.length} PENDING',
          title: 'Inbox',
          trailing: TextButton(
            onPressed: drafts.isEmpty || _busy ? null : _clear,
            child: const Text('CLEAR', style: kMonoLabel),
          ),
        ),
        const SizedBox(height: 16),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Import material', style: kSerifSection),
              const SizedBox(height: 8),
              const Text(
                'Screenshots, camera photos, or lecture PDFs. Everything is read on-device; nothing leaves the phone.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              // Equal heights when large text wraps one label
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: importing || _busy
                            ? null
                            : () => _importImages(ImageImportKind.gallery),
                        icon: const Icon(LucideIcons.images),
                        label: const Text('Screenshots'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: importing || _busy
                            ? null
                            : () => _importImages(ImageImportKind.camera),
                        icon: const Icon(LucideIcons.camera),
                        label: const Text('Take a picture'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: importing || _busy
                      ? null
                      : () => _importPdf((n) => n.pickAndImport()),
                  icon: const Icon(LucideIcons.fileText),
                  label: const Text('PDF'),
                ),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: importing
                    ? null
                    : () => _import((n) => n.pickAndImport()),
                icon: const Icon(LucideIcons.fileUp, size: 18),
                label: const Text('Import a shared deck (.mindstack)'),
              ),
              if (activity case final InboxImporting current) ...[
                const SizedBox(height: 12),
                _ImportProgress(
                  activity: current,
                  onCancel: switch (current.kind) {
                    ImportKind.pdf =>
                      ref.read(pdfImportProvider.notifier).cancel,
                    ImportKind.images =>
                      ref.read(imageImportProvider.notifier).cancel,
                    ImportKind.deckFile => null,
                  },
                ),
              ],
              if (pdfState case PdfImportFailed(
                :final message,
                :final canRetry,
              )) ...[
                const SizedBox(height: 12),
                _ImportError(
                  title: "This PDF couldn't be imported",
                  message: message,
                  onRetry: canRetry ? () => _importPdf((n) => n.retry()) : null,
                  onChooseAnother: () => _importPdf((n) => n.pickAndImport()),
                ),
              ],
              if (importState case ImportFailed(
                :final message,
                :final canRetry,
              )) ...[
                const SizedBox(height: 12),
                _ImportError(
                  message: message,
                  onRetry: canRetry ? () => _import((n) => n.retry()) : null,
                  onChooseAnother: () => _import((n) => n.pickAndImport()),
                ),
              ],
              if (imageState case ImageImportFailed(
                :final message,
                :final canRetry,
                :final canOpenSettings,
                :final canPickAgain,
                :final kind,
              )) ...[
                const SizedBox(height: 12),
                _ImageImportError(
                  message: message,
                  onRetry: canRetry ? _retryImages : null,
                  onOpenSettings: canOpenSettings ? _openSettings : null,
                  onPickAgain: canPickAgain && !importing && !_busy
                      ? () => _importImages(kind)
                      : null,
                  pickAgainLabel: kind == ImageImportKind.camera
                      ? 'Take another picture'
                      : 'Choose other images',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Text('Draft cards', style: kSerifSection)),
            if (drafts.isNotEmpty)
              const Flexible(
                child: Text(
                  'SWIPE LEFT TO DELETE',
                  style: kMonoMicro,
                  textAlign: TextAlign.end,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (lastImport != null && batch.isNotEmpty && !importing) ...[
          _LastImport(
            batch: lastImport,
            count: batch.length,
            onDiscard: _busy ? null : () => _discardBatch(batch),
          ),
          const SizedBox(height: 8),
        ],
        if (drafts.isEmpty && !importing)
          SoftCard(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                importState is ImportFailed || pdfState is PdfImportFailed
                    ? 'No drafts yet. Fix the import above.'
                    : 'No drafts yet. Import something above.',
              ),
            ),
          ),
        for (final draft in drafts) ...[
          // Screen readers cannot swipe, so deleting is also a custom action
          // (TalkBack's actions menu), with the same Undo.
          Semantics(
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Delete draft'): () =>
                  unawaited(_deleteDraft(draft)),
            },
            child: Dismissible(
              key: ValueKey(draft.id),
              direction: DismissDirection.endToStart,
              background: const _DeleteBackground(),
              onDismissed: (_) => unawaited(_deleteDraft(draft)),
              child: _DraftTile(draft: draft),
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Figma "Inbox (Loading State)": placeholders while any import reads.
        if (importing)
          for (var i = 0; i < 3; i++) ...[
            const _DraftSkeleton(),
            const SizedBox(height: 12),
          ],
        if (drafts.isNotEmpty)
          FilledButton(
            onPressed: selectedCount == 0 || _busy || !decksReady || importing
                ? null
                : _chooseDeck,
            child: Text('Save selected ($selectedCount) to a deck'),
          ),
      ],
    );
  }
}

class _DraftTile extends ConsumerStatefulWidget {
  final DraftCard draft;

  const _DraftTile({required this.draft});

  @override
  ConsumerState<_DraftTile> createState() => _DraftTileState();
}

class _DraftTileState extends ConsumerState<_DraftTile> {
  bool _toggling = false;

  Future<void> _toggle() async {
    setState(() => _toggling = true);
    final commands = ref.read(inboxCommandsProvider);
    await runSave(context, ref, () => commands.toggle(widget.draft.id));
    if (mounted) setState(() => _toggling = false);
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Round checkmark from Figma. IconButton keeps a 48 dp tap target.
          IconButton(
            tooltip: draft.selected
                ? 'Leave out this draft'
                : 'Keep this draft',
            onPressed: _toggling ? null : _toggle,
            icon: Icon(
              draft.selected ? LucideIcons.circleCheck : LucideIcons.circle,
              color: draft.selected ? AppColors.primary : AppColors.muted,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          PillLabel(draft.source.name),
                          Text(
                            isolateDirection(draft.sourceRef.toUpperCase()),
                            style: kMonoMicro,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => showEditDraftSheet(context, draft),
                      child: const Text('EDIT', style: kMonoLabel),
                    ),
                  ],
                ),
                ContentText(
                  draft.question,
                  style: kSerifTitle.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 4),
                if (draft.isMultipleChoice)
                  ChoiceList(
                    choices: draft.choices,
                    correctIndex: draft.correctIndex,
                    style: kBodySmall,
                  )
                else
                  ContentText(draft.answer, style: kBodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageImportError extends StatelessWidget {
  const _ImageImportError({
    required this.message,
    required this.onRetry,
    required this.onOpenSettings,
    this.onPickAgain,
    this.pickAgainLabel = 'Choose other images',
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSettings;

  /// Opens the same source again after images that held no cards
  final VoidCallback? onPickAgain;
  final String pickAgainLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "COULDN'T READ THIS IMAGE",
          style: kMonoLabel.copyWith(color: AppColors.danger),
        ),
        const SizedBox(height: 8),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message, style: const TextStyle(color: AppColors.muted)),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onRetry,
                    child: const Text('Try again'),
                  ),
                ),
              ],
              if (onOpenSettings != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onOpenSettings,
                    child: const Text('Open settings'),
                  ),
                ),
              ],
              if (onPickAgain != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onPickAgain,
                    child: Text(pickAgainLabel),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Figma frame "Inbox (Error State)".
class _ImportError extends StatelessWidget {
  final String title;
  final String message;

  /// Null hides Retry when the same file would fail again
  final VoidCallback? onRetry;
  final VoidCallback onChooseAnother;

  const _ImportError({
    this.title = "This file couldn't be read",
    required this.message,
    required this.onRetry,
    required this.onChooseAnother,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "COULDN'T READ THIS FILE",
          style: kMonoLabel.copyWith(color: AppColors.danger),
        ),
        const SizedBox(height: 8),
        const LinearProgressIndicator(value: 1, color: AppColors.danger),
        const SizedBox(height: 12),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: kSerifSection),
              const SizedBox(height: 6),
              Text(message, style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 12),
              if (onRetry != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onRetry,
                    child: const Text('Retry import'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: onChooseAnother,
                  child: const Text('Choose another file'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Where the newest drafts came from, with a way to throw them all away
class _LastImport extends StatelessWidget {
  const _LastImport({
    required this.batch,
    required this.count,
    required this.onDiscard,
  });

  final ImportBatch batch;

  /// Drafts of the batch still in the Inbox
  final int count;
  final VoidCallback? onDiscard;

  String get _from => switch (batch.source) {
    CardSource.slide => 'screenshots',
    CardSource.photo => 'a camera photo',
    CardSource.pdf => 'a PDF',
    CardSource.shared => '"${isolateDirection(batch.sourceRef)}"',
    CardSource.manual => 'manual entry',
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'LAST IMPORT · $count ${count == 1 ? 'DRAFT' : 'DRAFTS'} FROM '
            '${_from.toUpperCase()}',
            style: kMonoLabel,
          ),
        ),
        TextButton(onPressed: onDiscard, child: const Text('Discard these')),
      ],
    );
  }
}

/// The single progress row for whichever import is running: what is being
/// read, a bar, and Cancel for images and PDFs
class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.activity, required this.onCancel});

  final InboxImporting activity;

  /// Null for imports that cannot be stopped part-way
  final VoidCallback? onCancel;

  String get _label {
    final InboxImporting(:kind, :step, :steps, :cancelling) = activity;
    return switch (kind) {
      ImportKind.deckFile => 'READING DECK FILE…',
      ImportKind.pdf when cancelling => 'STOPPING AFTER THIS PAGE…',
      ImportKind.pdf when step == 0 => 'OPENING PDF…',
      ImportKind.pdf => 'READING PAGE $step OF $steps',
      ImportKind.images when cancelling => 'STOPPING AFTER THIS IMAGE…',
      ImportKind.images when steps == 0 => 'WAITING FOR IMAGES…',
      ImportKind.images => 'READING IMAGE $step OF $steps',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cancel = onCancel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              // Announced as it changes, so screen readers hear the progress.
              child: Semantics(
                liveRegion: true,
                child: Text(_label, style: kMonoLabel),
              ),
            ),
            if (cancel != null && activity.canCancel)
              TextButton(
                onPressed: activity.cancelling ? null : cancel,
                child: const Text('Cancel'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: activity.progress),
      ],
    );
  }
}

/// Placeholder draft shown while a file is read (Figma "Inbox (Loading State)").
class _DraftSkeleton extends StatelessWidget {
  const _DraftSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.chip,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    return ExcludeSemantics(
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [bar(48, 16), const SizedBox(width: 8), bar(56, 16)]),
            const SizedBox(height: 40),
            bar(200, 10),
            const SizedBox(height: 8),
            bar(double.infinity, 10),
          ],
        ),
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.trash2, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Text('Delete', style: TextStyle(color: Colors.white)),
        ],
      ),
    );
  }
}
