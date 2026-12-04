import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/calendar_entry.dart';
import '../domain/note_calendar.dart';
import 'calendar_input.dart';
import 'calendar_picker.dart';
import 'editor_field_focus.dart';

String calendarDays(int value) => "$value ${value == 1 ? 'day' : 'days'}";

String _countdown(DateTime today, DateTime date) {
  final left = calendarDaysBetween(today, date);
  if (left == 0) return 'Today';
  return left > 0 ? '${calendarDays(left)} left' : '${calendarDays(-left)} ago';
}

String calendarEntrySummary(
  CalendarEntry item,
  MaterialLocalizations local,
  DateTime today,
) {
  final date = item.date;
  final end = item.end;
  if (item.kind == CalendarEntryKind.studyDays) {
    final count = item.studyDates.length;
    final progress = item.goalDays == null
        ? '${calendarDays(count)} planned · Set a target'
        : '$count of ${calendarDays(item.goalDays!)} planned';
    return date == null
        ? progress
        : '$progress\nDue ${local.formatShortDate(date)} · ${_countdown(today, date)}';
  }
  if (end == null) {
    return '${local.formatMediumDate(date!)} · ${_countdown(today, date)}';
  }
  final count = item.durationDays!;
  final untilStart = calendarDaysBetween(today, date!);
  final untilEnd = calendarDaysBetween(today, end);
  final status = untilStart > 0
      ? 'Starts in ${calendarDays(untilStart)}'
      : untilEnd > 0
      ? '${calendarDays(untilEnd)} left'
      : untilEnd == 0
      ? 'Ends today'
      : 'Ended';
  return '${local.formatShortDate(date)} – ${local.formatShortDate(end)}\n'
      '${calendarDays(count)} · ${count - 1} ${count == 2 ? 'night' : 'nights'} · $status';
}

String calendarEntryLabel(CalendarEntryKind kind) => switch (kind) {
  CalendarEntryKind.date => 'Date',
  CalendarEntryKind.range => 'Date range',
  CalendarEntryKind.studyDays => 'Day goal',
};

class CalendarEntryEditor extends StatefulWidget {
  const CalendarEntryEditor({
    super.key,
    required this.kind,
    required this.onSave,
    this.suggestedDate,
    required this.weekStartsOn,
    this.onFieldFocus,
    this.item,
  });

  final CalendarEntryKind kind;
  final CalendarEntry? item;
  final DateTime? suggestedDate;
  final int weekStartsOn;
  final ValueChanged<CalendarEntry> onSave;
  final EditorFieldFocus? onFieldFocus;

  @override
  State<CalendarEntryEditor> createState() => _CalendarEntryEditorState();
}

class _CalendarEntryEditorState extends State<CalendarEntryEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.item?.title);
  late final target = TextEditingController(
    text: widget.item?.goalDays?.toString(),
  );
  late DateTime? date =
      widget.item?.date ??
      (widget.kind == CalendarEntryKind.date ? widget.suggestedDate : null);
  late DateTime? end = widget.item?.end;
  String? dateError;
  bool get study => widget.kind == CalendarEntryKind.studyDays;
  bool get range => widget.kind == CalendarEntryKind.range;

  Future<void> pick() async {
    final result = await pickCalendarDates(
      context,
      initial: date ?? widget.suggestedDate ?? clock.now(),
      first: DateTime(NoteCalendar.firstYear),
      last: DateTime(NoteCalendar.lastYear, 12, 31),
      weekStartsOn: widget.weekStartsOn,
      range: range,
      initialRange: range && date != null && end != null
          ? DateTimeRange(start: date!, end: end!)
          : null,
    );
    if (!mounted || result == null) return;
    setState(() {
      date = result.start;
      end = range ? result.end : null;
      dateError = null;
    });
  }

  void save() {
    final valid = form.currentState!.validate();
    if (!study && date == null) {
      setState(
        () => dateError = range ? 'Choose a date range.' : 'Choose a date.',
      );
      return;
    }
    if (!valid) return;
    widget.onSave(
      CalendarEntry(
        id: widget.item?.id,
        title: title.text.trim(),
        date: date,
        end: end,
        goalDays: study ? int.parse(target.text) : null,
        studyDates: study ? widget.item?.studyDates : null,
        goalMinutes: widget.item?.goalMinutes,
        logged: widget.item?.logged ?? const {},
      ),
    );
  }

  @override
  void dispose() {
    title.dispose();
    target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final from = date == null ? null : local.formatMediumDate(date!);
    final to = end == null ? null : local.formatMediumDate(end!);
    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CalendarInput(
            controller: title,
            onFieldFocus: widget.onFieldFocus,
            textInputAction: study
                ? TextInputAction.next
                : TextInputAction.done,
            decoration: InputDecoration(labelText: 'Name', counterText: ''),
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            validator: (value) =>
                value!.trim().isEmpty ? 'Enter a name.' : null,
          ),
          if (study)
            CalendarInput(
              controller: target,
              onFieldFocus: widget.onFieldFocus,
              onSubmitted: save,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Days needed'),
              validator: (value) {
                final count = int.tryParse(value ?? '') ?? 0;
                return count < 1 || count > CalendarEntry.maxStudyDays
                    ? 'Enter 1–${CalendarEntry.maxStudyDays} days.'
                    : null;
              },
            ),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              study
                  ? 'Deadline (optional)'
                  : range
                  ? 'Choose dates'
                  : 'Event date',
            ),
            subtitle: from == null
                ? null
                : Text(to == null ? from : '$from – $to'),
            trailing: study && date != null
                ? IconButton(
                    tooltip: 'Clear deadline',
                    onPressed: () => setState(() => date = null),
                    icon: const Icon(Icons.close),
                  )
                : const Icon(Icons.event_outlined),
            onTap: pick,
          ),
          if (dateError != null)
            Text(
              dateError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: save, child: const Text('Save')),
          ),
        ],
      ),
    );
  }
}
