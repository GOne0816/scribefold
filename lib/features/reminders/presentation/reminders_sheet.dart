import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../../notes/application/notes_controller.dart';
import '../../notes/domain/note.dart';
import '../../notes/presentation/library_sheet_frame.dart';
import '../../notes/presentation/note_sheet_frame.dart';
import '../application/reminder_service.dart';
import '../domain/note_reminder.dart';

Future<void> showNoteReminders(BuildContext context, Note note, String owner) =>
    showEditorNoteSheet<void>(
      context,
      builder: (_) => _RemindersSheet(note: note, owner: owner),
    );

Future<void> editReminder(
  BuildContext context,
  String owner,
  String note,
  ReminderTarget target,
) => showDialog<void>(
  context: context,
  builder: (_) => _ReminderDialog(owner: owner, note: note, target: target),
);

String _when(BuildContext context, DateTime date) {
  final local = MaterialLocalizations.of(context);
  return '${local.formatMediumDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
}

class _RemindersSheet extends ConsumerStatefulWidget {
  const _RemindersSheet({required this.note, required this.owner});
  final Note note;
  final String owner;

  @override
  ConsumerState<_RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends ConsumerState<_RemindersSheet> {
  late Future<List<NoteReminder>> items = _load();
  Future<List<NoteReminder>> _load() =>
      ref.read(reminderServiceProvider).list(widget.owner, widget.note.id);

  void _refresh() {
    if (!mounted) return;
    setState(() {
      items = _load();
    });
  }

  Future<void> _editTarget(ReminderTarget target) async {
    await editReminder(context, widget.owner, widget.note.id, target);
    _refresh();
  }

  Widget _addButton(BuildContext context, List<ReminderTarget> available) {
    final color = Theme.of(context).colorScheme.primary;
    if (available.length < 2) {
      return IconButton(
        tooltip: 'Add reminder',
        icon: const Icon(Icons.add_rounded, size: NexaUi.iconSize),
        color: color,
        onPressed: available.isEmpty
            ? null
            : () => _editTarget(available.single),
      );
    }
    final date = MaterialLocalizations.of(context);
    return PopupMenuButton<ReminderTarget>(
      tooltip: 'Add reminder',
      icon: Icon(Icons.add_rounded, size: NexaUi.iconSize, color: color),
      position: PopupMenuPosition.under,
      onSelected: _editTarget,
      itemBuilder: (_) => [
        for (final target in available)
          PopupMenuItem(
            value: target,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              horizontalTitleGap: 10,
              leading: Icon(_targetIcon(target), size: 18),
              title: Text(
                target.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: target.date == null
                  ? null
                  : Text(date.formatMediumDate(target.date!)),
            ),
          ),
      ],
    );
  }

  IconData _targetIcon(ReminderTarget target) =>
      target.id.isEmpty ? Icons.description_outlined : Icons.event_outlined;

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(
      notesProvider.select(
        (notes) => notes.where((note) => note.id == widget.note.id).firstOrNull,
      ),
    );
    if (ref.read(notesProvider.notifier).owner != widget.owner ||
        live == null ||
        live.isDeleted ||
        live.isPurged) {
      closeWorkspaceSheet(context);
      return const SizedBox.shrink();
    }
    ref.listen(reminderRevisionProvider, (_, _) => _refresh());
    final targets = {
      ReminderTarget.note.id: ReminderTarget.note,
      for (final item in calendarReminderTargets(
        live.isLocked ? widget.note : live,
      ))
        item.id: item,
    };
    return FutureBuilder<List<NoteReminder>>(
      future: items,
      builder: (context, snapshot) {
        final reminders =
            (snapshot.data ?? const <NoteReminder>[])
                .where((item) => targets.containsKey(item.item))
                .toList()
              ..sort((a, b) => a.when.compareTo(b.when));
        final scheduled = reminders.map((item) => item.item).toSet();
        final choices = [
          if (snapshot.hasData)
            for (final entry in targets.entries)
              if (!scheduled.contains(entry.key)) entry.value,
        ];
        return NoteSheetFrame(
          title: 'Reminders',
          icon: Icons.notifications_none_rounded,
          headerAction: _addButton(context, choices),
          closeLabel: 'Close reminders',
          body: switch (snapshot) {
            _ when snapshot.hasError => Align(
              heightFactor: 1,
              child: TextButton(
                onPressed: _refresh,
                child: const Text('Could not load. Retry'),
              ),
            ),
            _ when !snapshot.hasData => const SizedBox(
              height: NoteSheetFrame.rowHeight,
              child: Center(child: CircularProgressIndicator()),
            ),
            _ when reminders.isEmpty => const NoteSheetMessage(
              'No reminders scheduled',
            ),
            _ => ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              primary: false,
              itemCount: reminders.length,
              itemBuilder: (context, index) {
                final reminder = reminders[index];
                final target = targets[reminder.item]!;
                return ListTile(
                  leading: Icon(
                    _targetIcon(target),
                    size: NoteSheetFrame.rowIconSize,
                  ),
                  title: Text(
                    target.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _when(context, reminder.when),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(
                    Icons.edit_outlined,
                    size: NoteSheetFrame.rowIconSize,
                  ),
                  onTap: () => _editTarget(target),
                );
              },
            ),
          },
        );
      },
    );
  }
}

class _ReminderDialog extends ConsumerStatefulWidget {
  const _ReminderDialog({
    required this.owner,
    required this.note,
    required this.target,
  });
  final String owner, note;
  final ReminderTarget target;

  @override
  ConsumerState<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends ConsumerState<_ReminderDialog> {
  late final ReminderService service = ref.read(reminderServiceProvider);
  DateTime? chosen;
  NoteReminder? saved;
  bool busy = false, loading = true;
  String? error;

  bool get _sameOwner => ref.read(notesProvider.notifier).owner == widget.owner;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final reminders = await service.list(widget.owner, widget.note);
      if (!mounted) return;
      if (!_sameOwner) {
        Navigator.pop(context);
        return;
      }
      final now = clock.now();
      final date = widget.target.date;
      final morning = date == null
          ? null
          : DateTime(date.year, date.month, date.day, 9);
      setState(() {
        saved = reminders
            .where((item) => item.item == widget.target.id)
            .firstOrNull;
        chosen =
            saved?.when ??
            (morning != null && morning.isAfter(now)
                ? morning
                : DateTime(now.year, now.month, now.day, now.hour + 1));
        loading = false;
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load the reminder.';
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateUtils.dateOnly(clock.now());
    final value = chosen!;
    final initial = DateUtils.dateOnly(value);
    final maxDate = DateTime(now.year + 5, 12, 31);
    final day = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: initial.isAfter(maxDate) ? initial : maxDate,
    );
    if (mounted && day != null) {
      setState(() {
        chosen = DateTime(
          day.year,
          day.month,
          day.day,
          value.hour,
          value.minute,
        );
        error = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final value = chosen!;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
    );
    if (mounted && time != null) {
      setState(() {
        chosen = DateTime(
          value.year,
          value.month,
          value.day,
          time.hour,
          time.minute,
        );
        error = null;
      });
    }
  }

  bool _stillAvailable() {
    if (!_sameOwner) return false;
    final note = ref
        .read(notesProvider)
        .where((n) => n.id == widget.note)
        .firstOrNull;
    return note != null &&
        !note.isDeleted &&
        !note.isPurged &&
        (widget.target.id.isEmpty ||
            note.isLocked ||
            calendarReminderTargets(note)
                .any((target) => target.id == widget.target.id));
  }

  Future<void> _write({bool remove = false}) async {
    if (busy || !_stillAvailable()) return;
    final when = chosen;
    if (!remove && (when == null || !when.isAfter(clock.now()))) {
      setState(() => error = 'Choose a time in the future.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (remove) {
        await service.cancel(widget.owner, widget.note, widget.target.id);
      } else {
        final allowed = await service.permission();
        if (!mounted || !_stillAvailable()) return;
        if (!allowed) {
          setState(
            () => error = 'Allow Scribefold notifications in Android Settings to save reminders.',
          );
          return;
        }
        final note = ref
            .read(notesProvider)
            .firstWhere((n) => n.id == widget.note);
        final target =
            calendarReminderTargets(note)
                .where((item) => item.id == widget.target.id)
                .firstOrNull ??
            widget.target;
        await service.save(
          widget.owner,
          widget.note,
          target.id,
          when!,
          text: target.notificationText(note),
        );
        if (!mounted || !_sameOwner) return;
        if (!_stillAvailable()) {
          await service.cancel(widget.owner, widget.note, widget.target.id);
          return;
        }
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not update the reminder. Try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, _) {
      if (!_stillAvailable()) closeWorkspaceSheet(context);
    });
    final value = chosen;
    final local = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(saved == null ? 'Set reminder' : 'Edit reminder'),
      content: SizedBox(
        width: 330,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.target.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            if (loading) const Center(child: CircularProgressIndicator()),
            if (value != null) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : _pickDate,
                icon: const Icon(Icons.event_outlined),
                label: Text(local.formatMediumDate(value)),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : _pickTime,
                icon: const Icon(Icons.schedule_rounded),
                label: Text(
                  local.formatTimeOfDay(
                    TimeOfDay.fromDateTime(value),
                    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                      context,
                    ),
                  ),
                ),
              ),
              Text(
                'Android may deliver it later to save battery.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (saved != null)
          TextButton(
            onPressed: busy ? null : () => _write(remove: true),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (value != null)
          FilledButton(
            onPressed: busy ? null : _write,
            child: const Text('Save'),
          ),
      ],
    );
  }
}
