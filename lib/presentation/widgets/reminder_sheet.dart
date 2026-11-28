import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/reminders.dart';
import '../../application/settings.dart';
import '../../domain/reminder_scheduler.dart';
import '../../theme/app_theme.dart';
import '../save_feedback.dart';
import 'sheet_scaffold.dart';

/// Opens the daily study reminder settings: on/off, time, and what to do
/// when notifications are blocked
Future<void> showReminderSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const SheetScaffold(child: _ReminderSheet()),
  );
}

class _ReminderSheet extends ConsumerStatefulWidget {
  const _ReminderSheet();

  @override
  ConsumerState<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends ConsumerState<_ReminderSheet> {
  bool _busy = false;

  /// Set when the user refused permission while turning the reminder on
  bool _refused = false;

  /// Back from system settings: read the permission again and, if the
  /// reminder is on and now allowed, schedule it
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      ref.invalidate(reminderPermissionProvider);
      setState(() => _refused = false);
      unawaited(ref.read(reminderCommandsProvider).sync());
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    final commands = ref.read(reminderCommandsProvider);
    var outcome = ReminderOutcome.off;
    await runSave(context, ref, () async {
      if (on) {
        outcome = await commands.enable();
      } else {
        await commands.disable();
      }
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = outcome == ReminderOutcome.permissionDenied;
    });
  }

  Future<void> _pickTime(int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: 'Remind me at',
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    final commands = ref.read(reminderCommandsProvider);
    await runSave(
      context,
      ref,
      () => commands.setTime(picked.hour * 60 + picked.minute),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openSettings() async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await ref
        .read(reminderCommandsProvider)
        .openSystemSettings();
    if (opened || !mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "Couldn't open settings. Open Settings → Apps → MindStack → "
          'Notifications to allow them.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final permission = ref.watch(reminderPermissionProvider).valueOrNull;
    final minutes = settings.reminderMinutes;
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
    // On but blocked: the switch was on before notifications were turned off
    // in system settings.
    final blocked =
        _refused ||
        (settings.remindersEnabled && permission == ReminderPermission.denied);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Study reminder', style: kSerifTitle),
          const SizedBox(height: 4),
          const Text(
            'A daily notification at the time you pick. It is set on this '
            'phone; nothing is sent anywhere.',
            style: kBodySmall,
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily reminder'),
            subtitle: Text(
              settings.remindersEnabled ? 'On · every day at $time' : 'Off',
            ),
            value: settings.remindersEnabled,
            onChanged: _busy ? null : _toggle,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.clock),
            title: const Text('Time'),
            trailing: Text(time, style: kSerifSection),
            enabled: !_busy,
            onTap: () => _pickTime(minutes),
          ),
          if (blocked) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.tint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(LucideIcons.bellOff, color: AppColors.danger),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Notifications are blocked for MindStack',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Allow notifications in system settings, then come back '
                    'and turn the reminder on.',
                    style: kBodySmall,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _openSettings,
                      child: const Text('Open settings'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Reminders can arrive a few minutes late while the phone saves '
            'battery.',
            style: kBodySmall,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}
