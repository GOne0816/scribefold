import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'calendar_entry.dart';
import 'note_details.dart';

String calendarDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class CalendarCycle {
  const CalendarCycle(this.received, this.closedOn);

  final int received;
  final String closedOn;
}

class CalendarRepeat {
  CalendarRepeat(this.tracker, {String? id}) : id = id ?? const Uuid().v4();

  final String id;
  final NoteCalendar tracker;
  String get title => tracker.title;
}

class NoteCalendar {
  static const firstYear = 1900;
  static const lastYear = 2199;
  static const maxCycle = 366;
  static const _marker = 'nexa.calendar.v1';
  static const _settled = 'nexa.calendar.settled';
  static const _counts = 'nexa.calendar.counts';
  static const _start = 'nexa.calendar.start';
  static const _off = 'nexa.calendar.weekly-off';
  static const _dates = 'nexa.calendar.dates.';
  static const maxEntries = 41;
  static const _agenda = 'nexa.calendar.agenda';
  static const _repeats = 'nexa.calendar.repeats';
  static const _legacyRepeatId = 'legacy-repeat';
  static const _missed = 'nexa.calendar.skipped.';

  const NoteCalendar.empty()
    : title = 'Calendar',
      cycleSize = null,
      days = const [],
      history = const [],
      settledCount = 0,
      start = null,
      weeklyOff = const [],
      skipped = const [],
      entries = const [],
      repeats = const [];

  NoteCalendar._(
    this.title,
    this.cycleSize,
    List<String> days,
    List<CalendarCycle> history, {
    this.start,
    List<int> weeklyOff = const [],
    List<String> skipped = const [],
    List<CalendarEntry> entries = const [],
    List<CalendarRepeat> repeats = const [],
  }) : days = List.unmodifiable(days),
       history = List.unmodifiable(history),
       settledCount = history.fold(0, (total, cycle) => total + cycle.received),
       weeklyOff = List.unmodifiable(weeklyOff),
       skipped = List.unmodifiable(skipped),
       entries = List.unmodifiable(entries),
       repeats = List.unmodifiable(repeats);

  final String title;
  final int? cycleSize;
  final List<String> days, skipped;
  final List<CalendarCycle> history;
  final List<CalendarEntry> entries;
  final List<CalendarRepeat> repeats;
  final String? start;
  final List<int> weeklyOff;

  List<String> get completions => [for (final cycle in history) cycle.closedOn];
  final int settledCount;
  String? get settledThrough =>
      settledCount == 0 ? null : days[settledCount - 1];
  bool get plannedCycleClosed => start != null && isSettled(start!);
  bool get canUndoCycle =>
      history.isNotEmpty && (start == null || plannedCycleClosed);
  List<CalendarRepeat> get repeatItems => [
    if (cycleSize != null)
      CalendarRepeat(
        NoteCalendar._(
          title == 'Calendar' ? 'Repeating cycle' : title,
          cycleSize,
          days,
          history,
          start: start,
          weeklyOff: weeklyOff,
          skipped: skipped,
        ),
        id: _legacyRepeatId,
      ),
    ...repeats,
  ];

  int get itemCount => entries.length + repeatItems.length;
  String get summary => itemCount > 0
      ? '$itemCount calendar ${itemCount == 1 ? 'item' : 'items'}'
      : '${days.length} marked ${days.length == 1 ? 'date' : 'dates'}';

  bool isSettled(String day) {
    final cutoff = settledThrough;
    return cutoff != null && day.compareTo(cutoff) <= 0;
  }

  bool canMark(DateTime date) {
    final key = calendarDateKey(date);
    return date.year >= firstYear &&
        date.year <= lastYear &&
        !isSettled(key) &&
        !plannedCycleClosed &&
        (start == null || key.compareTo(start!) >= 0);
  }

  int cycleCount(DateTime today) {
    final limit = calendarDateKey(today);
    if (plannedCycleClosed) return history.last.received;
    return days
        .skip(settledCount)
        .takeWhile((day) => day.compareTo(limit) <= 0)
        .length;
  }

  int get markedCycleCount =>
      plannedCycleClosed ? history.last.received : days.length - settledCount;

  DateTime? expectedEnd(DateTime today) {
    final first = start;
    final size = cycleSize;
    if (first == null || size == null) return null;
    if (plannedCycleClosed) return DateTime.parse(settledThrough!);
    final received = markedCycleCount;
    if (received >= size) return DateTime.parse(days[settledCount + size - 1]);

    final marked = days.skip(settledCount).toSet();
    final lastMarked = marked.isEmpty ? null : DateTime.parse(days.last);
    final missed = skipped.toSet();
    final todayKey = calendarDateKey(today);
    // UTC civil dates avoid adding an hour across daylight-saving changes.
    var cursor = DateTime.parse(
      '${first.compareTo(todayKey) > 0 ? first : todayKey}T00:00:00Z',
    );
    var remaining = size - received;
    while (cursor.year <= lastYear) {
      final key = calendarDateKey(cursor);
      if (marked.contains(key)) {
        cursor = cursor.add(const Duration(days: 1));
        continue;
      }
      if (!missed.contains(key) &&
          !weeklyOff.contains(cursor.weekday) &&
          --remaining == 0) {
        final estimate = DateTime(cursor.year, cursor.month, cursor.day);
        return lastMarked != null && lastMarked.isAfter(estimate)
            ? lastMarked
            : estimate;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return null;
  }

  String _name(String value) =>
      value.trim().isEmpty ? 'Calendar' : value.trim();

  NoteCalendar configure(String title, int? size) {
    if (size != null && (size < 1 || size > maxCycle)) return this;
    return NoteCalendar._(
      _name(title),
      size,
      days,
      history,
      start: size == null ? null : start,
      weeklyOff: weeklyOff,
      skipped: skipped,
      entries: entries,
      repeats: repeats,
    );
  }

  /// Keep the pre-start ledger as a closed record and use a fresh target.
  NoteCalendar plan(String title, int size, DateTime date, List<int> off) {
    final key = calendarDateKey(date);
    if (!_validDate(key) ||
        size < 1 ||
        size > maxCycle ||
        !_validWeekdays(off) ||
        (isSettled(key) && key != start)) {
      return this;
    }
    final earlier = days
        .skip(settledCount)
        .takeWhile((day) => day.compareTo(key) < 0)
        .length;
    final cycles = [...history];
    if (earlier > 0) {
      final last = days[settledCount + earlier - 1];
      final closedOn = cycles.lastOrNull?.closedOn;
      cycles.add(
        CalendarCycle(
          earlier,
          closedOn != null && closedOn.compareTo(last) > 0 ? closedOn : last,
        ),
      );
    }
    return NoteCalendar._(
      _name(title),
      size,
      days,
      cycles,
      start: key,
      weeklyOff: [...off]..sort(),
      skipped: skipped,
      entries: entries,
      repeats: repeats,
    );
  }

  NoteCalendar saveEntry(CalendarEntry entry) {
    final next = [...entries];
    final index = next.indexWhere((existing) => existing.id == entry.id);
    if (index == -1) {
      if (itemCount >= maxEntries) return this;
      next.add(entry);
    } else {
      next[index] = entry;
    }
    return _withEntries(next);
  }

  NoteCalendar removeEntry(String id) =>
      _withEntries(entries.where((entry) => entry.id != id).toList());

  NoteCalendar _withEntries(List<CalendarEntry> next) => NoteCalendar._(
    title,
    cycleSize,
    days,
    history,
    start: start,
    weeklyOff: weeklyOff,
    skipped: skipped,
    entries: next,
    repeats: repeats,
  );

  NoteCalendar saveRepeat(CalendarRepeat repeat) {
    if (!repeatItems.any((item) => item.id == repeat.id) &&
        itemCount >= maxEntries) {
      return this;
    }
    return _replaceRepeat(repeat.id, repeat);
  }

  NoteCalendar removeRepeat(String id) => _replaceRepeat(id, null);

  NoteCalendar _replaceRepeat(String id, CalendarRepeat? replacement) {
    final next = [...repeats];
    final index = next.indexWhere((item) => item.id == id);
    if (index >= 0) next.removeAt(index);
    if (replacement != null) {
      next.insert(index < 0 ? next.length : index, replacement);
    }
    final migratingLegacy = id == _legacyRepeatId && cycleSize != null;
    return NoteCalendar._(
      title,
      migratingLegacy ? null : cycleSize,
      migratingLegacy ? const [] : days,
      migratingLegacy ? const [] : history,
      start: migratingLegacy ? null : start,
      weeklyOff: migratingLegacy ? const [] : weeklyOff,
      skipped: migratingLegacy ? const [] : skipped,
      entries: entries,
      repeats: next,
    );
  }

  NoteCalendar tapCycleDate(DateTime day) {
    final key = calendarDateKey(day);
    if (cycleSize == null || !canMark(day)) return this;
    if (skipped.contains(key)) return clearSkip(day);
    if (days.contains(key)) {
      return skip(day);
    }
    return toggle(day);
  }

  NoteCalendar toggle(DateTime day) {
    if (!canMark(day)) return this;
    final key = calendarDateKey(day);
    final next = [...days];
    if (!next.remove(key)) next.add(key);
    next.sort();
    return _withDays(next, skipped.where((date) => date != key).toList());
  }

  NoteCalendar skip(DateTime day) {
    if (cycleSize == null || !canMark(day)) return this;
    final key = calendarDateKey(day);
    if (skipped.contains(key)) return this;
    return _withDays(
      days.where((date) => date != key).toList(),
      [...skipped, key]..sort(),
    );
  }

  NoteCalendar clearSkip(DateTime day) {
    final key = calendarDateKey(day);
    if (!canMark(day) || !skipped.contains(key)) return this;
    return _withDays(days, skipped.where((date) => date != key).toList());
  }

  NoteCalendar _withDays(List<String> marked, List<String> missed) =>
      NoteCalendar._(
        title,
        cycleSize,
        marked,
        history,
        start: start,
        weeklyOff: weeklyOff,
        skipped: missed,
        entries: entries,
        repeats: repeats,
      );

  bool canCloseCycle(DateTime today) {
    final size = cycleSize;
    final closedOn = history.lastOrNull?.closedOn;
    return size != null &&
        !plannedCycleClosed &&
        cycleCount(today) >= size &&
        (closedOn == null || calendarDateKey(today).compareTo(closedOn) >= 0);
  }

  NoteCalendar closeCycle(DateTime today) => !canCloseCycle(today)
      ? this
      : NoteCalendar._(
          title,
          cycleSize,
          days,
          [...history, CalendarCycle(cycleSize!, calendarDateKey(today))],
          start: start,
          weeklyOff: weeklyOff,
          skipped: skipped,
          entries: entries,
          repeats: repeats,
        );

  NoteCalendar undoCycle() => !canUndoCycle
      ? this
      : NoteCalendar._(
          title,
          cycleSize,
          days,
          history.sublist(0, history.length - 1),
          start: start,
          weeklyOff: weeklyOff,
          skipped: skipped,
          entries: entries,
          repeats: repeats,
        );

  /// Keep the established Details representation for syncing, templates, and
  /// readers that can display the calendar's rows as ordinary fields.
  NoteDetails toDetails() => NoteDetails(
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
      if (history.any((cycle) => cycle.received != cycleSize))
        DetailEntry(
          id: _counts,
          label: 'Received per closed cycle',
          value: history.map((cycle) => cycle.received).join(', '),
        ),
      if (start != null)
        DetailEntry(id: _start, label: 'Cycle start', value: start!),
      if (weeklyOff.isNotEmpty)
        DetailEntry(
          id: _off,
          label: 'Weekly days off (Mon = 1)',
          value: weeklyOff.join(', '),
        ),
      ..._dateRows(_dates, 'Dates', days),
      if (entries.isNotEmpty)
        DetailEntry(
          id: _agenda,
          label: 'Calendar items',
          value: jsonEncode(entries.map((entry) => entry.toJson()).toList()),
        ),
      if (repeats.isNotEmpty)
        DetailEntry(
          id: _repeats,
          label: 'Repeating cycles',
          value: jsonEncode([
            for (final item in repeats)
              {'id': item.id, 'tracker': item.tracker.toDetails().toJson()},
          ]),
        ),
      ..._dateRows(_missed, 'Skipped', skipped),
    ],
  );

  static Iterable<DetailEntry> _dateRows(
    String prefix,
    String label,
    List<String> dates,
  ) sync* {
    final byDecade = <int, List<String>>{};
    for (final date in dates) {
      final decade = int.parse(date.substring(0, 3)) * 10;
      byDecade.putIfAbsent(decade, () => []).add(date);
    }
    for (final entry in byDecade.entries) {
      yield DetailEntry(
        id: '$prefix${entry.key}',
        label: '$label ${entry.key}–${entry.key + 9}',
        value: entry.value.join(', '),
      );
    }
  }

  static NoteCalendar? fromDetails(
    NoteDetails details, {
    bool cycleOnly = false,
  }) {
    final rows = details.rows;
    if (rows.first.id != _marker || rows.length < 2 || rows[1].id != _settled) {
      return null;
    }
    final setting = rows.first.value.trim();
    final size = int.tryParse(setting);
    if (setting.isNotEmpty && size == null) return null;
    final values = <String, String>{};
    final days = <String>[], skipped = <String>[];
    for (final row in rows.skip(2)) {
      if (row.id.startsWith(_dates)) {
        days.addAll(_items(row.value));
      } else if (row.id.startsWith(_missed)) {
        skipped.addAll(_items(row.value));
      } else if ([
        _counts,
        _start,
        _off,
        if (!cycleOnly) ...[_agenda, _repeats],
      ].contains(row.id)) {
        values[row.id] = row.value.trim();
      } else {
        return null;
      }
    }
    final List<CalendarEntry> entries;
    final repeats = <CalendarRepeat>[];
    try {
      entries = values.containsKey(_agenda)
          ? CalendarEntry.decode(values[_agenda]!, maxEntries: maxEntries)
          : const [];
      if (values.containsKey(_repeats)) {
        final payload = jsonDecode(values[_repeats]!) as List;
        if (entries.length + payload.length + (size == null ? 0 : 1) >
            maxEntries) {
          return null;
        }
        final ids = <String>{if (size != null) _legacyRepeatId};
        for (final value in payload) {
          final item = value as Map<String, dynamic>;
          final id = item['id'] as String;
          final tracker = fromDetails(
            NoteDetails.fromJson(item['tracker'] as Map<String, dynamic>),
            cycleOnly: true,
          );
          if (id.isEmpty ||
              !ids.add(id) ||
              tracker == null ||
              tracker.cycleSize == null) {
            return null;
          }
          repeats.add(CalendarRepeat(tracker, id: id));
        }
      }
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
    final completions = _items(rows[1].value);
    final counts = values.containsKey(_counts)
        ? _items(values[_counts]!).map(int.tryParse).toList()
        : List<int?>.filled(completions.length, size);
    final off = _items(values[_off] ?? '').map(int.tryParse).toList();
    if (counts.length != completions.length ||
        counts.contains(null) ||
        off.contains(null)) {
      return null;
    }
    return _validated(
      details.displayName,
      size,
      days,
      [
        for (var i = 0; i < completions.length; i++)
          CalendarCycle(counts[i]!, completions[i]),
      ],
      start: values[_start],
      weeklyOff: off.cast<int>(),
      skipped: skipped,
      entries: entries,
      repeats: repeats,
    );
  }

  static List<String> _items(String value) => value.trim().isEmpty
      ? []
      : value.split(',').map((item) => item.trim()).toList();

  static bool _validDate(String date) {
    final parsed = DateTime.tryParse(date);
    return parsed != null &&
        parsed.year >= firstYear &&
        parsed.year <= lastYear &&
        calendarDateKey(parsed) == date;
  }

  static bool _validWeekdays(List<int> days) =>
      days.length <= 6 &&
      days.toSet().length == days.length &&
      days.every((d) => d >= 1 && d <= 7);

  static NoteCalendar? fromTiffinPreview(String value) {
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      return _validated(
        'Tiffin',
        26,
        List<String>.from(data['dates'] as List),
        [
          for (final stamp in List<String>.from(data['payments'] as List))
            CalendarCycle(26, stamp),
        ],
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
    List<CalendarCycle> history, {
    String? start,
    List<int> weeklyOff = const [],
    List<String> skipped = const [],
    List<CalendarEntry> entries = const [],
    List<CalendarRepeat> repeats = const [],
  }) {
    final marked = days.toSet();
    if ((size != null && (size < 1 || size > maxCycle)) ||
        (start != null && (size == null || !_validDate(start))) ||
        !_validWeekdays(weeklyOff) ||
        marked.length != days.length ||
        skipped.toSet().length != skipped.length ||
        !days.every(_validDate) ||
        !skipped.every((day) => _validDate(day) && !marked.contains(day))) {
      return null;
    }
    days.sort();
    final missed = [...skipped]..sort();
    var settled = 0;
    String? previous;
    for (final cycle in history) {
      settled += cycle.received;
      if (cycle.received < 1 ||
          settled > days.length ||
          !_validDate(cycle.closedOn) ||
          cycle.closedOn.compareTo(days[settled - 1]) < 0 ||
          (previous != null && cycle.closedOn.compareTo(previous) < 0)) {
        return null;
      }
      previous = cycle.closedOn;
    }
    if (start != null &&
        settled < days.length &&
        days[settled].compareTo(start) < 0) {
      return null;
    }
    return NoteCalendar._(
      title,
      size,
      days,
      history,
      start: start,
      weeklyOff: weeklyOff,
      skipped: missed,
      entries: entries,
      repeats: repeats,
    );
  }
}
