import 'package:intl/intl.dart';

import '../../notes/domain/calendar_entry.dart';
import '../../notes/domain/note.dart';

class ReminderTarget {
  const ReminderTarget(this.id, this.title, [this.date, this.calendarTitle]);
  factory ReminderTarget.calendar(
    String blockId,
    CalendarEntry entry, {
    required String calendarTitle,
  }) => ReminderTarget(
    '$blockId/${entry.id}',
    entry.title,
    entry.date,
    calendarTitle,
  );

  static const note = ReminderTarget('', 'This note');
  final String id, title;
  final DateTime? date;
  final String? calendarTitle;

  ({String id, String title, DateTime? date, String? calendar})
  get description =>
      (id: id, title: title, date: date, calendar: calendarTitle);

  Map<String, String> notificationText(Note note) {
    if (note.isLocked) return const {};
    final noteName = note.displayTitle.trim();
    final day = date;
    if (day == null) return {'title': noteName, 'body': 'Note reminder'};
    final calendar = calendarTitle?.trim();
    return {
      'title': title,
      'body': [
        noteName,
        if (calendar != null && calendar.isNotEmpty) calendar,
        DateFormat.yMMMd().format(day),
      ].join(' · '),
    };
  }
}

Iterable<ReminderTarget> calendarReminderTargets(Note note) sync* {
  for (final block in note.blocks) {
    final calendar = block.calendar;
    if (calendar == null) continue;
    for (final entry in calendar.entries) {
      if (entry.date != null) {
        yield ReminderTarget.calendar(
          block.id,
          entry,
          calendarTitle: calendar.title,
        );
      }
    }
  }
}

class NoteReminder {
  const NoteReminder(this.item, this.when);
  factory NoteReminder.fromMap(Map<Object?, Object?> raw) => NoteReminder(
    raw['item'] as String,
    DateTime.fromMillisecondsSinceEpoch(raw['whenMs'] as int),
  );
  final String item;
  final DateTime when;
}
