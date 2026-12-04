import 'dart:convert';

import 'package:uuid/uuid.dart';

enum CalendarEntryKind { date, range, studyDays }

DateTime _civil(DateTime day) => DateTime.utc(day.year, day.month, day.day);

int calendarDaysBetween(DateTime from, DateTime to) =>
    _civil(to).difference(_civil(from)).inDays;

class CalendarEntry {
  CalendarEntry({
    String? id,
    required this.title,
    this.date,
    this.end,
    this.goalDays,
    Iterable<DateTime>? studyDates,
    this.goalMinutes,
    Map<DateTime, int> logged = const {},
  }) : id = id ?? const Uuid().v4(),
       _hasExplicitStudyDates = studyDates != null,
       studyDates = Set.unmodifiable((studyDates ?? logged.keys).map(_civil)),
       logged = Map.unmodifiable(logged);

  static const maxStudyDays = 366;
  final String id, title;
  final DateTime? date, end;
  final int? goalDays;
  final Set<DateTime> studyDates;
  final bool _hasExplicitStudyDates;

  // Existing minute goals remain available as historical data.
  final int? goalMinutes;
  final Map<DateTime, int> logged;
  int get loggedMinutes =>
      logged.values.fold(0, (sum, minutes) => sum + minutes);

  CalendarEntryKind get kind => goalDays != null || goalMinutes != null
      ? CalendarEntryKind.studyDays
      : end != null
      ? CalendarEntryKind.range
      : CalendarEntryKind.date;

  int? get durationDays =>
      end == null ? null : calendarDaysBetween(date!, end!) + 1;

  bool hasStudyDate(DateTime day) => studyDates.contains(_civil(day));

  bool includes(DateTime day) {
    final civil = _civil(day);
    if (studyDates.contains(civil)) return true;
    final start = date;
    return start != null &&
        !civil.isBefore(_civil(start)) &&
        !civil.isAfter(_civil(end ?? start));
  }

  bool canSchedule(DateTime day) =>
      hasStudyDate(day) ||
      (studyDates.length < (goalDays ?? maxStudyDays) &&
          (date == null || calendarDaysBetween(day, date!) >= 0));

  CalendarEntry toggleStudyDate(DateTime day) {
    if (kind != CalendarEntryKind.studyDays || !canSchedule(day)) return this;
    final key = _civil(day);
    final next = {...studyDates};
    if (!next.remove(key)) next.add(key);
    return CalendarEntry(
      id: id,
      title: title,
      date: date,
      goalDays: goalDays,
      studyDates: next,
      goalMinutes: goalMinutes,
      logged: logged,
    );
  }

  static String _dateKey(DateTime date) =>
      _civil(date).toIso8601String().substring(0, 10);

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    if (date != null) 'date': _dateKey(date!),
    if (end != null) 'end': _dateKey(end!),
    if (goalDays != null) 'goalDays': goalDays,
    // Archived minute goals are hashed using their original wire format.
    if (goalDays != null || _hasExplicitStudyDates)
      'studyDates': (studyDates.toList()..sort()).map(_dateKey).toList(),
    if (goalMinutes != null) 'goal': goalMinutes,
    if (logged.isNotEmpty)
      'logged': {
        for (final day in logged.keys.toList()..sort())
          _dateKey(day): logged[day],
      },
  };

  static CalendarEntry fromJson(Map<String, dynamic> json) {
    DateTime? readDate(String? key) {
      if (key == null) return null;
      final parsed = DateTime.tryParse('${key}T00:00:00Z');
      if (parsed == null ||
          parsed.year < 1900 ||
          parsed.year > 2199 ||
          _dateKey(parsed) != key) {
        throw const FormatException('Invalid calendar item date.');
      }
      return parsed;
    }

    final id = json['id'] as String;
    final title = json['title'] as String;
    final date = readDate(json['date'] as String?);
    final end = readDate(json['end'] as String?);
    final goal = json['goal'] as int?;
    final goalDays = json['goalDays'] as int?;
    final rawStudyDates = json['studyDates'] as List?;
    final studyDates = rawStudyDates
        ?.map((day) => readDate(day as String)!)
        .toSet();
    final logged = <DateTime, int>{
      for (final item
          in (json['logged'] as Map<String, dynamic>? ?? {}).entries)
        readDate(item.key)!: item.value as int,
    };
    final study = goal != null || goalDays != null;
    if (id.isEmpty ||
        title.trim().isEmpty ||
        (!study && (date == null || (studyDates?.isNotEmpty ?? false))) ||
        (study && end != null) ||
        (goal == null && logged.isNotEmpty) ||
        (goal != null && (goal < 1 || goal > 60000)) ||
        (goalDays != null && (goalDays < 1 || goalDays > maxStudyDays)) ||
        (end != null && (date == null || end.isBefore(date))) ||
        (studyDates != null &&
            (studyDates.length > maxStudyDays ||
                studyDates.length != rawStudyDates!.length)) ||
        logged.length > maxStudyDays ||
        logged.values.any((minutes) => minutes < 1 || minutes > 1440)) {
      throw const FormatException('Invalid calendar item.');
    }
    return CalendarEntry(
      id: id,
      title: title,
      date: date,
      end: end,
      goalDays: goalDays,
      studyDates: studyDates,
      goalMinutes: goal,
      logged: logged,
    );
  }

  static List<CalendarEntry> decode(String value, {required int maxEntries}) {
    final items = jsonDecode(value) as List;
    if (items.length > maxEntries) {
      throw const FormatException('Too many calendar items.');
    }
    final entries = [
      for (final item in items)
        CalendarEntry.fromJson(item as Map<String, dynamic>),
    ];
    if (entries.map((entry) => entry.id).toSet().length != entries.length) {
      throw const FormatException('Duplicate calendar item.');
    }
    return entries;
  }
}
