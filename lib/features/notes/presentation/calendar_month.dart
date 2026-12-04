import 'package:flutter/material.dart';

import '../domain/calendar_entry.dart';
import '../domain/note_calendar.dart';

DateTime calendarWeekStart(DateTime date, int weekdayIndex) =>
    DateUtils.addDaysToDate(date, -((date.weekday % 7 - weekdayIndex) % 7));

Duration calendarMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 180);

enum CalendarCue {
  event,
  range,
  goal,
  deadline,
  cycle,
  cycleStart,
  missed,
  bookmark;

  IconData get icon => switch (this) {
    event => Icons.event_available_rounded,
    range => Icons.date_range_rounded,
    goal || deadline => Icons.flag_rounded,
    cycle || cycleStart => Icons.repeat_rounded,
    missed => Icons.remove_rounded,
    bookmark => Icons.bookmark_rounded,
  };

  String get label => switch (this) {
    event => 'Event',
    range => 'Date range',
    goal => 'Planned day',
    deadline => 'Goal deadline',
    cycle => 'Completed cycle day',
    cycleStart => 'Cycle starts',
    missed => 'Missed cycle day',
    bookmark => 'Bookmarked day',
  };

  Color color(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return switch (this) {
      event => dark ? const Color(0xffefbc65) : const Color(0xff815400),
      range => dark ? const Color(0xff83d6d0) : const Color(0xff006a65),
      goal ||
      deadline => dark ? const Color(0xffa6c7ff) : const Color(0xff244f9a),
      cycle ||
      cycleStart => dark ? const Color(0xff83d9ab) : const Color(0xff17633e),
      missed => scheme.error,
      bookmark => scheme.onSurfaceVariant,
    };
  }

  bool get hollow => this == deadline || this == cycleStart;
}

class _CalendarPage extends StatelessWidget {
  const _CalendarPage({
    required this.page,
    required this.direction,
    required this.child,
  });

  final DateTime page;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = calendarMotion(context);
    if (duration == Duration.zero) return child;
    final sign = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final key = ValueKey(page);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (page, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(sign * direction * .10, 0),
              end: Offset.zero,
            ).animate(animation),
            child: page,
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final page in previous)
              Positioned.fill(
                child: ExcludeSemantics(child: IgnorePointer(child: page)),
              ),
            ?current,
          ],
        ),
        child: SizedBox(key: key, child: child),
      ),
    );
  }
}

class CalendarMonth extends StatelessWidget {
  const CalendarMonth({
    super.key,
    required this.month,
    required this.today,
    required this.rangeItems,
    required this.selectedDate,
    required this.marked,
    required this.missed,
    required this.weeklyOff,
    required this.onTap,
    required this.onMove,
    this.cues = const {},
    this.pageDirection = 0,
    this.markerLabel = 'Completed',
    this.weekStartsOn,
    this.firstMonth,
    this.lastMonth,
    this.canSelect,
    this.onMonthLabelTap,
  });

  final DateTime month, today;
  final List<CalendarEntry> rangeItems;
  final DateTime? selectedDate;
  final Map<String, Set<CalendarCue>> cues;
  final int pageDirection;
  final String markerLabel;
  final int? weekStartsOn;
  final DateTime? firstMonth, lastMonth;
  final bool Function(DateTime)? canSelect;
  final VoidCallback? onMonthLabelTap;
  final Set<String> marked, missed;
  final Set<int> weeklyOff;
  final ValueChanged<DateTime> onTap;
  final ValueChanged<int> onMove;
  static const dayHeight = 44.0;
  static const markerSize = 32.0;
  static const markerRadius = 10.0;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final weekday = weekStartsOn ?? local.firstDayOfWeekIndex;
    final first = firstMonth ?? DateTime(NoteCalendar.firstYear);
    final last = lastMonth ?? DateTime(NoteCalendar.lastYear, 12);
    final offset = (month.weekday % 7 - weekday) % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final rows = (offset + days + 6) ~/ 7;
    final todayKey = calendarDateKey(today);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: onMonthLabelTap == null
                    ? Text(
                        local.formatMonthYear(month),
                        style: theme.textTheme.titleSmall,
                        textAlign: TextAlign.center,
                      )
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: onMonthLabelTap,
                          child: Text(local.formatMonthYear(month)),
                        ),
                      ),
              ),
            ),
            IconButton(
              tooltip: 'Previous calendar month',
              visualDensity: VisualDensity.compact,
              onPressed: !month.isAfter(first) ? null : () => onMove(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: 'Next calendar month',
              visualDensity: VisualDensity.compact,
              onPressed: !month.isBefore(last) ? null : () => onMove(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        _CalendarPage(
          page: month,
          direction: pageDirection,
          child: Table(
            children: [
              TableRow(
                children: [
                  for (var i = 0; i < 7; i++)
                    Center(
                      child: Text(
                        local.narrowWeekdays[(weekday + i) % 7],
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                ],
              ),
              for (var row = 0; row < rows; row++)
                TableRow(
                  children: List.generate(7, (column) {
                    final day = 1 + row * 7 + column - offset;
                    if (day < 1 || day > days) {
                      return const SizedBox(height: dayHeight);
                    }
                    final date = DateTime(month.year, month.month, day);
                    final key = calendarDateKey(date);
                    final ranges = rangeItems
                        .where((item) => item.includes(date))
                        .toList();
                    final rangeStart =
                        column == 0 ||
                        day == 1 ||
                        !ranges.any(
                          (item) => item.includes(
                            DateTime(month.year, month.month, day - 1),
                          ),
                        );
                    final rangeEnd =
                        column == 6 ||
                        day == days ||
                        !ranges.any(
                          (item) => item.includes(
                            DateTime(month.year, month.month, day + 1),
                          ),
                        );
                    final selected =
                        selectedDate != null &&
                        DateUtils.isSameDay(date, selectedDate);
                    return _CalendarDay(
                      date: date,
                      keyDate: key,
                      label: local.formatFullDate(date),
                      rangeCount: ranges.length,
                      cues: cues[key] ?? const {},
                      markerLabel: markerLabel,
                      rangeStart: rangeStart,
                      rangeEnd: rangeEnd,
                      selected: selected,
                      marked: marked.contains(key),
                      missed: missed.contains(key),
                      off: weeklyOff.contains(date.weekday),
                      today: key == todayKey,
                      onTap: canSelect?.call(date) == false
                          ? null
                          : () => onTap(date),
                    );
                  }),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class CalendarWeek extends StatelessWidget {
  const CalendarWeek({
    super.key,
    required this.anchor,
    required this.selectedDate,
    this.weekStartsOn,
    required this.today,
    required this.rangeItems,
    this.cues = const {},
    this.marked = const {},
    this.missed = const {},
    this.weeklyOff = const {},
    this.markerLabel = 'Completed',
    this.pageDirection = 0,
    required this.onTap,
    required this.onMove,
  });

  final DateTime anchor, today;
  final DateTime? selectedDate;
  final int? weekStartsOn;
  final List<CalendarEntry> rangeItems;
  final Set<String> marked, missed;
  final Set<int> weeklyOff;
  final Map<String, Set<CalendarCue>> cues;
  final String markerLabel;
  final int pageDirection;
  final ValueChanged<DateTime> onTap;
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final start = calendarWeekStart(
      anchor,
      weekStartsOn ?? local.firstDayOfWeekIndex,
    );
    final end = DateUtils.addDaysToDate(start, 6);
    final firstMonth = local.formatMonthYear(start);
    final title = DateUtils.isSameMonth(start, end)
        ? firstMonth
        : '$firstMonth – ${local.formatMonthYear(end)}';
    final canMoveBack =
        DateUtils.addDaysToDate(anchor, -7).year >= NoteCalendar.firstYear;
    final canMoveForward =
        DateUtils.addDaysToDate(anchor, 7).year <= NoteCalendar.lastYear;
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity.abs() < 100) return;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        final forward = rtl ? velocity > 0 : velocity < 0;
        if (forward ? canMoveForward : canMoveBack) onMove(forward ? 1 : -1);
      },
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous week',
                visualDensity: VisualDensity.compact,
                onPressed: canMoveBack ? () => onMove(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Next week',
                visualDensity: VisualDensity.compact,
                onPressed: canMoveForward ? () => onMove(1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          _CalendarPage(
            page: start,
            direction: pageDirection,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(child: _day(context, local, start, i, colors)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _day(
    BuildContext context,
    MaterialLocalizations local,
    DateTime start,
    int offset,
    ColorScheme colors,
  ) {
    final date = DateUtils.addDaysToDate(start, offset);
    final theme = Theme.of(context);
    final ranges = rangeItems.where((item) => item.includes(date)).toList();
    final key = calendarDateKey(date);
    return Column(
      children: [
        ExcludeSemantics(
          child: Text(
            local.narrowWeekdays[date.weekday % 7],
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        if (date.year < NoteCalendar.firstYear ||
            date.year > NoteCalendar.lastYear)
          const SizedBox(height: CalendarMonth.dayHeight)
        else
          _CalendarDay(
            date: date,
            keyDate: key,
            label: local.formatFullDate(date),
            rangeCount: ranges.length,
            rangeStart:
                offset == 0 ||
                !ranges.any(
                  (item) => item.includes(DateUtils.addDaysToDate(date, -1)),
                ),
            rangeEnd:
                offset == 6 ||
                !ranges.any(
                  (item) => item.includes(DateUtils.addDaysToDate(date, 1)),
                ),
            selected: DateUtils.isSameDay(date, selectedDate),
            today: DateUtils.isSameDay(date, today),
            cues: cues[key] ?? const {},
            markerLabel: markerLabel,
            marked: marked.contains(key),
            missed: missed.contains(key),
            off: weeklyOff.contains(date.weekday),
            onTap: () => onTap(date),
          ),
      ],
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.date,
    required this.keyDate,
    required this.label,
    required this.rangeCount,
    required this.cues,
    required this.markerLabel,
    required this.rangeStart,
    required this.rangeEnd,
    required this.selected,
    required this.marked,
    required this.missed,
    required this.off,
    required this.today,
    required this.onTap,
  });

  final DateTime date;
  final String keyDate, label, markerLabel;
  final int rangeCount;
  final Set<CalendarCue> cues;
  final bool rangeStart, rangeEnd, selected, marked, missed, off, today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inRange = rangeCount > 0;
    final overlapping = rangeCount > 1;
    final hasFill = marked || missed;
    final ink =
        (missed
                ? CalendarCue.missed
                : markerLabel == 'Planned'
                ? CalendarCue.goal
                : CalendarCue.cycle)
            .color(colors);
    final rangeColor = CalendarCue.range.color(colors);
    final dotCues = CalendarCue.values.where((cue) {
      if (!cues.contains(cue)) return false;
      if (cue == CalendarCue.deadline) return !cues.contains(CalendarCue.goal);
      if (cue == CalendarCue.cycleStart) {
        return !cues.contains(CalendarCue.cycle);
      }
      return true;
    }).toList();
    const radius = Radius.circular(CalendarMonth.markerRadius);
    final statuses = [
      if (overlapping)
        '$rangeCount overlapping ranges'
      else if (inRange)
        'In date range',
      ...cues.map((cue) => cue.label),
      if (marked) markerLabel,
      if (missed) 'Missed',
      if (off) 'Weekly day off',
    ];
    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        value: statuses.isEmpty ? null : statuses.join(', '),
        button: true,
        enabled: onTap != null,
        selected: selected,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            // A held date must not trigger a tracker edit on release.
            onLongPress: onTap == null ? null : () {},
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.focused) &&
                      !states.contains(WidgetState.pressed)
                  ? colors.primary.withValues(alpha: .10)
                  : Colors.transparent,
            ),
            child: SizedBox(
              width: double.infinity,
              height: CalendarMonth.dayHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.maxWidth
                      .clamp(0.0, CalendarMonth.markerSize)
                      .toDouble();
                  final inset = (constraints.maxWidth - size) / 2;
                  final vertical = (CalendarMonth.dayHeight - size) / 2;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      if (inRange)
                        PositionedDirectional(
                          start: rangeStart ? inset : 0,
                          end: rangeEnd ? inset : 0,
                          top: vertical,
                          bottom: vertical,
                          child: DecoratedBox(
                            key: ValueKey('calendar-range-$keyDate'),
                            decoration: BoxDecoration(
                              color: rangeColor.withValues(
                                alpha: overlapping ? .33 : .17,
                              ),
                              borderRadius: BorderRadiusDirectional.horizontal(
                                start: rangeStart ? radius : Radius.zero,
                                end: rangeEnd ? radius : Radius.zero,
                              ),
                            ),
                          ),
                        ),
                      if (dotCues.isNotEmpty)
                        Positioned(
                          bottom: 1,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final cue in dotCues)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 0.5,
                                  ),
                                  child: DecoratedBox(
                                    key: ValueKey(
                                      cue == CalendarCue.event
                                          ? 'calendar-dot-$keyDate'
                                          : 'calendar-${cue.name}-$keyDate',
                                    ),
                                    decoration: BoxDecoration(
                                      color: cue.hollow
                                          ? null
                                          : cue.color(colors),
                                      border: cue.hollow
                                          ? Border.all(color: cue.color(colors))
                                          : null,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const SizedBox.square(dimension: 4),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      AnimatedContainer(
                        key: ValueKey('calendar-selection-$keyDate'),
                        duration: calendarMotion(context),
                        curve: Curves.easeOutCubic,
                        width: size,
                        height: size,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: hasFill
                              ? Color.alphaBlend(
                                  ink.withValues(alpha: .19),
                                  colors.surfaceContainerLow,
                                )
                              : null,
                          borderRadius: const BorderRadius.all(radius),
                          border: today || selected
                              ? Border.all(
                                  color: selected
                                      ? colors.primary
                                      : colors.outline,
                                  width: selected ? 1.6 : 1,
                                )
                              : null,
                        ),
                        child: Text(
                          '${date.day}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: onTap == null
                                ? colors.onSurface.withValues(alpha: .36)
                                : hasFill
                                ? ink
                                : off
                                ? colors.onSurfaceVariant
                                : colors.onSurface,
                            decoration: missed
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
