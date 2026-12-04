import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../domain/calendar_entry.dart';
import 'calendar_month.dart';

Future<DateTimeRange?> pickCalendarDates(
  BuildContext context, {
  required DateTime first,
  required DateTime last,
  required DateTime initial,
  required int weekStartsOn,
  bool range = false,
  DateTimeRange? initialRange,
}) => showDialog<DateTimeRange>(
  context: context,
  builder: (_) => CalendarPickerDialog(
    first: first,
    last: last,
    initial: initial,
    weekStartsOn: weekStartsOn,
    range: range,
    initialRange: initialRange,
  ),
);

class CalendarPickerDialog extends StatefulWidget {
  const CalendarPickerDialog({
    super.key,
    required this.first,
    required this.last,
    required this.initial,
    required this.weekStartsOn,
    required this.range,
    this.initialRange,
  });

  final DateTime first, last, initial;
  final int weekStartsOn;
  final bool range;
  final DateTimeRange? initialRange;

  @override
  State<CalendarPickerDialog> createState() => _CalendarPickerDialogState();
}

class _CalendarPickerDialogState extends State<CalendarPickerDialog> {
  late DateTime month = _monthOf(
    widget.initialRange?.start ?? _clamp(widget.initial),
  );
  late DateTime? start = widget.range
      ? widget.initialRange?.start
      : _clamp(widget.initial);
  late DateTime? end = widget.initialRange?.end;
  bool jumping = false;
  int pageDirection = 0;

  DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  DateTime _clamp(DateTime date) {
    final day = DateUtils.dateOnly(date);
    if (day.isBefore(widget.first)) return widget.first;
    if (day.isAfter(widget.last)) return widget.last;
    return day;
  }

  void _select(DateTime day) {
    setState(() {
      if (!widget.range || start == null || end != null) {
        start = day;
        end = null;
      } else if (day.isBefore(start!)) {
        end = start;
        start = day;
      } else {
        end = day;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final from = start;
    final to = end;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      title: Text(widget.range ? 'Select date range' : 'Select date'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (jumping)
              Wrap(
                spacing: 12,
                children: [
                  DropdownButton<int>(
                    value: month.year,
                    items: [
                      for (
                        var year = widget.first.year;
                        year <= widget.last.year;
                        year++
                      )
                        DropdownMenuItem(
                          value: year,
                          child: Text(local.formatYear(DateTime(year))),
                        ),
                    ],
                    onChanged: (year) {
                      if (year != null) {
                        setState(
                          () => month = _monthOf(
                            _clamp(DateTime(year, month.month)),
                          ),
                        );
                      }
                    },
                  ),
                  DropdownButton<int>(
                    value: month.month,
                    items: [
                      for (var i = 1; i <= 12; i++)
                        if (DateUtils.isSameMonth(
                          _clamp(DateTime(month.year, i)),
                          DateTime(month.year, i),
                        ))
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              local.formatMonthYear(DateTime(month.year, i)),
                            ),
                          ),
                    ],
                    onChanged: (i) {
                      if (i != null) {
                        setState(() {
                          month = DateTime(month.year, i);
                          jumping = false;
                        });
                      }
                    },
                  ),
                ],
              ),
            CalendarMonth(
              month: month,
              today: clock.now(),
              weekStartsOn: widget.weekStartsOn,
              firstMonth: _monthOf(widget.first),
              lastMonth: _monthOf(widget.last),
              canSelect: (date) =>
                  !date.isBefore(widget.first) && !date.isAfter(widget.last),
              onMonthLabelTap: () => setState(() => jumping = !jumping),
              rangeItems: [
                if (from != null && to != null)
                  CalendarEntry(id: 'preview', title: '', date: from, end: to),
              ],
              selectedDate: to ?? from,
              pageDirection: pageDirection,
              marked: const {},
              missed: const {},
              weeklyOff: const {},
              onTap: _select,
              onMove: (offset) => setState(() {
                pageDirection = offset;
                month = DateTime(month.year, month.month + offset);
              }),
            ),
            if (widget.range)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  from == null
                      ? 'Choose a start date'
                      : to == null
                      ? '${local.formatShortDate(from)} · Choose an end date'
                      : '${local.formatShortDate(from)} – ${local.formatShortDate(to)}',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: from == null || (widget.range && to == null)
              ? null
              : () => Navigator.pop(
                  context,
                  DateTimeRange(start: from, end: to ?? from),
                ),
          child: Text(widget.range ? 'Save' : 'OK'),
        ),
      ],
    );
  }
}
