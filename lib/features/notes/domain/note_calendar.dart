import 'dart:convert';

import 'note_details.dart';

String calendarDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class NoteCalendar {
  static const firstYear = 1900;
  static const lastYear = 2199;
  static const maxCycle = 366;
  static const _marker = 'nexa.calendar.v1';
  static const _settled = 'nexa.calendar.settled';

  const NoteCalendar.empty()
    : title = 'Calendar',
      cycleSize = null,
      days = const [],
      completions = const [];

  NoteCalendar._(
    this.title,
    this.cycleSize,
    List<String> days,
    List<String> completions,
  ) : days = List.unmodifiable(days),
      completions = List.unmodifiable(completions);

  final String title;
  final int? cycleSize;
  final List<String> days, completions;

  int get settledCount => completions.length * (cycleSize ?? 0);
  String? get settledThrough =>
      settledCount == 0 ? null : days[settledCount - 1];
  String get summary =>
      '${days.length} marked ${days.length == 1 ? 'date' : 'dates'}';

  bool isSettled(String day) {
    final cutoff = settledThrough;
    return cutoff != null && day.compareTo(cutoff) <= 0;
  }

  int cycleCount(DateTime today) {
    final limit = calendarDateKey(today);
    return days
        .skip(settledCount)
        .takeWhile((day) => day.compareTo(limit) <= 0)
        .length;
  }

  NoteCalendar configure(String title, int? size) {
    if (size != null && (size < 1 || size > maxCycle)) return this;
    final name = title.trim();
    return NoteCalendar._(
      name.isEmpty ? 'Calendar' : name,
      completions.isEmpty ? size : cycleSize,
      days,
      completions,
    );
  }

  NoteCalendar toggle(DateTime day) {
    final key = calendarDateKey(day);
    if (day.year < firstYear || day.year > lastYear || isSettled(key)) {
      return this;
    }
    final next = [...days];
    if (!next.remove(key)) next.add(key);
    next.sort();
    return NoteCalendar._(title, cycleSize, next, completions);
  }

  bool canCloseCycle(DateTime today) {
    final size = cycleSize;
    return size != null &&
        cycleCount(today) >= size &&
        (completions.isEmpty ||
            calendarDateKey(today).compareTo(completions.last) >= 0);
  }

  NoteCalendar closeCycle(DateTime today) => !canCloseCycle(today)
      ? this
      : NoteCalendar._(title, cycleSize, days, [
          ...completions,
          calendarDateKey(today),
        ]);

  NoteCalendar undoCycle() => completions.isEmpty
      ? this
      : NoteCalendar._(
          title,
          cycleSize,
          days,
          completions.sublist(0, completions.length - 1),
        );

  /// Older clients read, copy and save this as a regular Details block. The
  /// reserved row identity distinguishes it from a user-created Details block.
  NoteDetails toDetails() {
    final byDecade = <int, List<String>>{};
    for (final day in days) {
      final decade = int.parse(day.substring(0, 3)) * 10;
      byDecade.putIfAbsent(decade, () => []).add(day);
    }
    return NoteDetails(
      name: title,
      rows: [
        DetailEntry(
          id: _marker,
          label: 'Days per cycle',
          value: cycleSize?.toString() ?? '',
        ),
        DetailEntry(
          id: _settled,
          label: 'Cycles closed on',
          value: completions.join(', '),
        ),
        for (final entry in byDecade.entries)
          DetailEntry(
            id: 'nexa.calendar.dates.${entry.key}',
            label: 'Dates ${entry.key}–${entry.key + 9}',
            value: entry.value.join(', '),
          ),
      ],
    );
  }

  static NoteCalendar? fromDetails(NoteDetails details) {
    final rows = details.rows;
    if (rows.first.id != _marker ||
        rows.length < 2 ||
        rows[1].id != _settled ||
        rows.skip(2).any((row) => !row.id.startsWith('nexa.calendar.dates.'))) {
      return null;
    }
    final setting = rows.first.value.trim();
    final size = int.tryParse(setting);
    if (setting.isNotEmpty && size == null) return null;
    List<String> dates(String value) => value.trim().isEmpty
        ? []
        : value.split(',').map((date) => date.trim()).toList();
    return _validated(
      details.displayName,
      size,
      rows.skip(2).expand((row) => dates(row.value)).toList(),
      dates(rows[1].value),
    );
  }

  static NoteCalendar? fromTiffinPreview(String value) {
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      return _validated(
        'Tiffin',
        26,
        List<String>.from(data['dates'] as List),
        List<String>.from(data['payments'] as List),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  static NoteCalendar? _validated(
    String title,
    int? size,
    List<String> days,
    List<String> completions,
  ) {
    bool validDate(String date) {
      final parsed = DateTime.tryParse(date);
      return parsed != null &&
          parsed.year >= firstYear &&
          parsed.year <= lastYear &&
          calendarDateKey(parsed) == date;
    }

    if ((size != null && (size < 1 || size > maxCycle)) ||
        (size == null && completions.isNotEmpty) ||
        completions.length * (size ?? 0) > days.length ||
        days.toSet().length != days.length ||
        !days.every(validDate) ||
        !completions.every(validDate)) {
      return null;
    }
    days.sort();
    for (var i = 0; i < completions.length; i++) {
      if (completions[i].compareTo(days[(i + 1) * size! - 1]) < 0 ||
          (i > 0 && completions[i].compareTo(completions[i - 1]) < 0)) {
        return null;
      }
    }
    return NoteCalendar._(title, size, days, completions);
  }
}
