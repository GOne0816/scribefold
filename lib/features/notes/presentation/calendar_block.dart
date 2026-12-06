import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/calendar_entry.dart';
import '../domain/note_calendar.dart';
import 'block_drag_listener.dart';
import 'calendar_agenda.dart';
import 'calendar_cycle_editor.dart';
import 'calendar_month.dart';
import 'editor_field_focus.dart';

enum _View { calendar, entryForm, cycleForm, details, history, remove }

enum _Add { date, range, goal, cycle, importDates }

enum _Action { edit, remove, close, reopen, next, history, reminder }

class CalendarBlock extends StatefulWidget {
  const CalendarBlock({
    super.key,
    required this.calendar,
    required this.reorderIndex,
    this.previousTiffin,
    this.onChanged,
    this.onReminder,
    this.onFieldFocus,
    this.weekStartsOn,
  });

  final NoteCalendar calendar;
  final int reorderIndex;
  final NoteCalendar? previousTiffin;
  final ValueChanged<NoteCalendar>? onChanged;
  final ValueChanged<CalendarEntry>? onReminder;
  final EditorFieldFocus? onFieldFocus;
  final int? weekStartsOn;

  @override
  State<CalendarBlock> createState() => _CalendarBlockState();
}

class _CalendarBlockState extends State<CalendarBlock> {
  _View view = _View.calendar;
  _View returnView = _View.calendar;
  bool showMonth = false, nextCycle = false;
  int pageDirection = 0;
  late DateTime month = _monthOf(clock.now());
  NoteCalendar? pendingCalendar;
  DateTime? selectedDay, weekAnchor, draftDate;
  ({String id, bool isCycle})? tracking;
  String? entryId, cycleId;
  CalendarEntryKind newKind = CalendarEntryKind.date;

  NoteCalendar get calendar => pendingCalendar ?? widget.calendar;
  bool get editable => widget.onChanged != null;
  int get weekStartsOn =>
      widget.weekStartsOn ??
      MaterialLocalizations.of(context).firstDayOfWeekIndex;

  static DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);
  CalendarEntry? _entry(String? id) =>
      calendar.entries.where((item) => item.id == id).firstOrNull;
  CalendarRepeat? _cycle(String? id) =>
      calendar.repeatItems.where((item) => item.id == id).firstOrNull;

  @override
  void didUpdateWidget(covariant CalendarBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.calendar, oldWidget.calendar)) pendingCalendar = null;
  }

  void _commit(NoteCalendar next) {
    final update = widget.onChanged;
    if (update == null || identical(calendar, next)) return;
    setState(() => pendingCalendar = next);
    update(next);
  }

  void _navigate(_View next) {
    FocusScope.of(context).unfocus();
    setState(() => view = next);
  }

  void _focusDay(DateTime day) {
    selectedDay = day;
    weekAnchor = day;
    month = _monthOf(day);
    pageDirection = 0;
  }

  void _startAdding(_Add choice) {
    entryId = null;
    cycleId = null;
    nextCycle = false;
    returnView = _View.calendar;
    draftDate = _visibleDay(clock.now()) ?? (showMonth ? month : weekAnchor);
    switch (choice) {
      case _Add.cycle:
        _navigate(_View.cycleForm);
      case _Add.importDates:
        _saveCycle(widget.previousTiffin!);
      case _Add.date || _Add.range || _Add.goal:
        newKind = switch (choice) {
          _Add.range => CalendarEntryKind.range,
          _Add.goal => CalendarEntryKind.studyDays,
          _ => CalendarEntryKind.date,
        };
        _navigate(_View.entryForm);
    }
  }

  void _saveEntry(CalendarEntry item) {
    if (entryId != null && _entry(entryId) == null) {
      _navigate(_View.calendar);
      return;
    }
    _commit(calendar.saveEntry(item));
    if (item.kind == CalendarEntryKind.studyDays) {
      tracking = (id: item.id, isCycle: false);
    } else {
      tracking = null;
      _focusDay(item.date!);
    }
    _navigate(_View.calendar);
  }

  void _saveCycle(NoteCalendar tracker) {
    if (cycleId != null && _cycle(cycleId) == null) {
      _navigate(_View.calendar);
      return;
    }
    final item = CalendarRepeat(tracker, id: cycleId);
    _commit(calendar.saveRepeat(item));
    tracking = (id: item.id, isCycle: true);
    final start = DateTime.tryParse(tracker.start ?? '');
    final today = clock.now();
    if (start != null && (nextCycle || calendarDaysBetween(today, start) > 0)) {
      _focusDay(start);
    }
    _navigate(_View.calendar);
  }

  DateTime? _visibleDay(DateTime today) {
    final day = selectedDay ?? DateUtils.dateOnly(today);
    if (showMonth) return DateUtils.isSameMonth(day, month) ? day : null;
    final start = calendarWeekStart(weekAnchor ?? day, weekStartsOn);
    final offset = calendarDaysBetween(start, day);
    return offset >= 0 && offset < 7 ? day : null;
  }

  void _selectDay(DateTime day) {
    FocusScope.of(context).unfocus();
    setState(() => _focusDay(day));
    final active = tracking;
    if (!editable || active == null) return;
    final goal = active.isCycle ? null : _entry(active.id);
    final repeat = active.isCycle ? _cycle(active.id) : null;
    if (goal != null) {
      final updated = goal.toggleStudyDate(day);
      if (!identical(updated, goal)) _commit(calendar.saveEntry(updated));
    }
    if (repeat != null) {
      final tracker = repeat.tracker;
      final updated = tracker.tapCycleDate(day);
      if (!identical(updated, tracker)) {
        _commit(calendar.saveRepeat(CalendarRepeat(updated, id: repeat.id)));
      }
    }
  }

  void _openDetails(CalendarEntry item) {
    entryId = item.id;
    cycleId = null;
    _navigate(_View.details);
  }

  void _handleAction(
    _Action action,
    CalendarEntry? item,
    CalendarRepeat? repeat,
  ) {
    entryId = item?.id;
    cycleId = repeat?.id;
    returnView = view;
    final tracker = repeat?.tracker;
    final today = clock.now();
    switch (action) {
      case _Action.edit || _Action.next:
        nextCycle = action == _Action.next;
        _navigate(repeat == null ? _View.entryForm : _View.cycleForm);
      case _Action.remove:
        _navigate(_View.remove);
      case _Action.reminder:
        if (item != null) widget.onReminder?.call(item);
      case _Action.close || _Action.reopen:
        if (tracker == null || repeat == null) return;
        final next = action == _Action.close
            ? tracker.closeCycle(today)
            : tracker.undoCycle();
        _commit(calendar.saveRepeat(CalendarRepeat(next, id: repeat.id)));
      case _Action.history:
        _navigate(_View.history);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final today = clock.now();
    final item = _entry(entryId);
    final repeat = _cycle(cycleId);
    final selected = _visibleDay(today);
    final goals = calendar.entries
        .where((item) => item.kind == CalendarEntryKind.studyDays)
        .toList();
    final repeats = calendar.repeatItems;
    final active = tracking;
    final goal = active?.isCycle == false ? _entry(active?.id) : null;
    final trackingCycle = active?.isCycle == true ? _cycle(active?.id) : null;
    final heading = switch (view) {
      _View.calendar => calendar.title,
      _View.entryForm =>
        item == null
            ? 'Add ${calendarEntryLabel(newKind).toLowerCase()}'
            : 'Edit item',
      _View.cycleForm =>
        nextCycle
            ? 'Start next cycle'
            : repeat == null
            ? 'Add cycle'
            : 'Edit cycle',
      _View.details => item?.title ?? 'Calendar item',
      _View.history => repeat == null ? 'Previous time log' : 'Cycle details',
      _View.remove => 'Remove item?',
    };
    final content = switch (view) {
      _View.calendar => _calendar(today, goals, repeats, goal, trackingCycle),
      _View.entryForm => CalendarEntryEditor(
        kind: item?.kind ?? newKind,
        item: item,
        suggestedDate: item == null ? draftDate : null,
        weekStartsOn: weekStartsOn,
        onSave: _saveEntry,
        onFieldFocus: widget.onFieldFocus,
      ),
      _View.cycleForm => CalendarCycleEditor(
        tracker: repeat?.tracker,
        nextCycle: nextCycle,
        weekStartsOn: weekStartsOn,
        onSave: _saveCycle,
        onFieldFocus: widget.onFieldFocus,
      ),
      _View.details => _details(item, local, today),
      _View.history => _history(repeat?.tracker, local),
      _View.remove => _removal(item, repeat),
    };

    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (view != _View.calendar)
                  IconButton(
                    tooltip: 'Back to calendar',
                    onPressed: () => _navigate(
                      view == _View.details ? _View.calendar : returnView,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                Expanded(
                  child: BlockDragListener(
                    index: widget.reorderIndex,
                    enabled: editable && view == _View.calendar,
                    child: Row(
                      children: [
                        if (editable && view == _View.calendar)
                          Padding(
                            padding: const EdgeInsets.only(left: 2, right: 6),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            heading,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (view == _View.details && editable && item != null)
                  _actions(item, null, today),
                if (view == _View.calendar) ...[
                  if (editable &&
                      goal == null &&
                      trackingCycle == null &&
                      calendar.cycleSize == null &&
                      selected != null &&
                      selectedDay != null &&
                      calendar.canMark(selected))
                    _bookmarkButton(selected),
                  IconButton(
                    tooltip: showMonth ? 'Hide month' : 'Show month',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      final visible = _visibleDay(today);
                      if (showMonth) {
                        weekAnchor = visible ?? month;
                      } else {
                        month = _monthOf(weekAnchor ?? selectedDay ?? today);
                      }
                      pageDirection = 0;
                      showMonth = !showMonth;
                    }),
                    icon: Icon(
                      showMonth
                          ? Icons.view_week_rounded
                          : Icons.calendar_view_month_rounded,
                      size: 21,
                    ),
                  ),
                  if (goals.isNotEmpty || repeats.isNotEmpty)
                    _trackMenu(goals, repeats, goal, trackingCycle),
                  if (editable && calendar.itemCount < NoteCalendar.maxEntries)
                    _addMenu(),
                ],
              ],
            ),
            content,
          ],
        ),
      ),
    );
  }

  Widget _bookmarkButton(DateTime date) {
    final marked = calendar.days.contains(calendarDateKey(date));
    return IconButton(
      tooltip: marked ? 'Clear mark' : 'Mark day',
      visualDensity: VisualDensity.compact,
      onPressed: () => _commit(calendar.toggle(date)),
      icon: Icon(
        marked ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
        size: 19,
      ),
    );
  }

  Widget _addMenu() {
    final colors = Theme.of(context).colorScheme;
    return _CalendarMenu<_Add>(
      tooltip: 'Add calendar item',
      onSelected: _startAdding,
      items: [
        _menuItem(_Add.date, 'Event', CalendarCue.event),
        _menuItem(_Add.range, 'Date range', CalendarCue.range),
        _menuItem(_Add.goal, 'Day goal', CalendarCue.goal),
        _menuItem(_Add.cycle, 'Repeating cycle', CalendarCue.cycle),
        if (widget.previousTiffin != null && calendar.repeatItems.isEmpty)
          const PopupMenuItem(
            value: _Add.importDates,
            child: Text('Import previous dates'),
          ),
      ],
      child: _pill(
        color: colors.primary,
        icon: Icons.add_rounded,
        label: 'Add',
        dropdown: true,
      ),
    );
  }

  Widget _calendar(
    DateTime today,
    List<CalendarEntry> goals,
    List<CalendarRepeat> repeats,
    CalendarEntry? goal,
    CalendarRepeat? repeat,
  ) {
    final colors = Theme.of(context).colorScheme;
    final selected = _visibleDay(today);
    final anchor = weekAnchor ?? selectedDay ?? today;
    final tracker = repeat?.tracker;
    final ranges = calendar.entries
        .where((item) => item.kind == CalendarEntryKind.range)
        .toList();
    final cues = _cues(goals, repeats, goal, repeat);
    final markerLabel = goal == null ? 'Completed' : 'Planned';
    final dates =
        tracker?.days.toSet() ??
        (goal?.studyDates.map(calendarDateKey).toSet() ?? const <String>{});
    final missed = tracker?.skipped.toSet() ?? const <String>{};
    final eventItems = selected == null
        ? const <CalendarEntry>[]
        : calendar.entries.where(
            (item) =>
                item.kind != CalendarEntryKind.studyDays &&
                item.includes(selected),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: colors.outlineVariant.withValues(alpha: .7)),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 1),
          child: AnimatedSize(
            key: const ValueKey('calendar-month-reveal'),
            alignment: Alignment.topCenter,
            duration: calendarMotion(context),
            curve: Curves.easeOutCubic,
            child: RepaintBoundary(
              child: showMonth
                  ? CalendarMonth(
                      month: month,
                      today: today,
                      weekStartsOn: weekStartsOn,
                      rangeItems: ranges,
                      selectedDate: selected,
                      cues: cues,
                      markerLabel: markerLabel,
                      marked: dates,
                      missed: missed,
                      weeklyOff: tracker?.weeklyOff.toSet() ?? const {},
                      pageDirection: pageDirection,
                      onMove: (offset) => setState(() {
                        pageDirection = offset;
                        month = DateTime(month.year, month.month + offset);
                      }),
                      onTap: _selectDay,
                    )
                  : CalendarWeek(
                      today: today,
                      anchor: anchor,
                      selectedDate: selected,
                      weekStartsOn: weekStartsOn,
                      rangeItems: ranges,
                      cues: cues,
                      markerLabel: markerLabel,
                      marked: dates,
                      missed: missed,
                      weeklyOff: tracker?.weeklyOff.toSet() ?? const {},
                      pageDirection: pageDirection,
                      onTap: _selectDay,
                      onMove: (offset) => setState(() {
                        pageDirection = offset;
                        weekAnchor = DateUtils.addDaysToDate(
                          anchor,
                          offset * 7,
                        );
                      }),
                    ),
            ),
          ),
        ),
        if (eventItems.isNotEmpty || goal != null || repeat != null)
          _calendarFooter(eventItems, goal, repeat, today, selected),
      ],
    );
  }

  Map<String, Set<CalendarCue>> _cues(
    List<CalendarEntry> goals,
    List<CalendarRepeat> repeats,
    CalendarEntry? activeGoal,
    CalendarRepeat? activeRepeat,
  ) {
    final cues = <String, Set<CalendarCue>>{};
    void show(String date, CalendarCue cue) =>
        (cues[date] ??= <CalendarCue>{}).add(cue);
    for (final item in calendar.entries) {
      if (item.kind == CalendarEntryKind.date) {
        show(calendarDateKey(item.date!), CalendarCue.event);
      }
    }
    for (final item in goals) {
      final deadline = item.date;
      if (deadline != null) {
        show(calendarDateKey(deadline), CalendarCue.deadline);
      }
      if (item.id == activeGoal?.id) continue;
      for (final day in item.studyDates) {
        show(calendarDateKey(day), CalendarCue.goal);
      }
    }
    for (final item in repeats) {
      final tracker = item.tracker;
      if (tracker.start case final start?) show(start, CalendarCue.cycleStart);
      if (item.id == activeRepeat?.id) continue;
      for (final day in tracker.days) {
        show(day, CalendarCue.cycle);
      }
      for (final day in tracker.skipped) {
        show(day, CalendarCue.missed);
      }
    }
    if (calendar.cycleSize == null) {
      for (final day in calendar.days) {
        show(day, CalendarCue.bookmark);
      }
    }
    return cues;
  }

  Widget _trackMenu(
    List<CalendarEntry> goals,
    List<CalendarRepeat> repeats,
    CalendarEntry? goal,
    CalendarRepeat? repeat,
  ) {
    final colors = Theme.of(context).colorScheme;
    final color = repeat != null
        ? CalendarCue.cycle.color(colors)
        : goal != null
        ? CalendarCue.goal.color(colors)
        : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: _CalendarMenu<({String id, bool isCycle})>(
        tooltip: 'Choose calendar tracker',
        onSelected: (value) =>
            setState(() => tracking = value.id.isEmpty ? null : value),
        items: [
          PopupMenuItem(
            value: (id: '', isCycle: false),
            child: _menuLabel(
              'Calendar overview',
              Icons.grid_view_rounded,
              colors.onSurfaceVariant,
              selected: goal == null && repeat == null,
            ),
          ),
          const PopupMenuDivider(),
          for (final item in goals)
            _menuItem(
              (id: item.id, isCycle: false),
              item.title,
              CalendarCue.goal,
              description: 'Day goal',
              selected: goal?.id == item.id,
            ),
          for (final item in repeats)
            _menuItem(
              (id: item.id, isCycle: true),
              item.title,
              CalendarCue.cycle,
              description: 'Repeating cycle',
              selected: repeat?.id == item.id,
            ),
        ],
        child: _pill(color: color, label: 'Track', dropdown: true),
      ),
    );
  }

  Widget _calendarFooter(
    Iterable<CalendarEntry> dayItems,
    CalendarEntry? goal,
    CalendarRepeat? repeat,
    DateTime today,
    DateTime? selected,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tracker = repeat?.tracker;
    final trackerName = goal?.title ?? repeat?.title;
    final hasDayItems = dayItems.isNotEmpty;
    final progress = trackerName == null
        ? null
        : Text(
            _trackingProgress(goal, tracker),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: hasDayItems ? TextAlign.start : TextAlign.end,
            style: theme.textTheme.labelSmall,
          );
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 2),
      child: Row(
        children: [
          if (hasDayItems)
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final item in dayItems)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 5),
                        child: TextButton(
                          onPressed: () => _openDetails(item),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: _pill(
                            color: _cue(item.kind).color(colors),
                            icon: _cue(item.kind).icon,
                            label: item.title,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (trackerName != null && progress != null) ...[
            if (hasDayItems) const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: hasDayItems ? 0 : 5,
                  top: 2,
                  bottom: 2,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      trackerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color:
                            (tracker == null
                                    ? CalendarCue.goal
                                    : CalendarCue.cycle)
                                .color(colors),
                      ),
                    ),
                    if (hasDayItems) progress,
                    if (selected != null)
                      _trackingStatus(tracker, goal, selected),
                  ],
                ),
              ),
            ),
            if (!hasDayItems)
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: progress,
                ),
              ),
            if (editable || tracker != null || goal?.logged.isNotEmpty == true)
              _actions(goal, repeat, today),
          ],
        ],
      ),
    );
  }

  String _trackingProgress(CalendarEntry? goal, NoteCalendar? tracker) {
    final target = tracker?.cycleSize ?? goal?.goalDays;
    final count = tracker?.markedCycleCount ?? goal!.studyDates.length;
    return [
      '${target == null ? count : '$count/$target'} ${tracker == null ? 'planned' : 'done'}',
      if (tracker?.plannedCycleClosed == true)
        'Closed'
      else if (target != null)
        '${(target - count).clamp(0, target)} left',
    ].join(' · ');
  }

  Widget _trackingStatus(
    NoteCalendar? tracker,
    CalendarEntry? goal,
    DateTime day,
  ) {
    final theme = Theme.of(context);
    final key = calendarDateKey(day);
    final (label, icon, cue) = switch (tracker) {
      null when goal!.hasStudyDate(day) => (
        'Planned',
        Icons.check_rounded,
        CalendarCue.goal,
      ),
      null when !goal!.canSchedule(day) => (
        'Goal limit',
        Icons.flag_rounded,
        null,
      ),
      null => ('Tap to plan', Icons.touch_app_outlined, null),
      NoteCalendar(:final days) when days.contains(key) => (
        'Completed',
        Icons.check_rounded,
        CalendarCue.cycle,
      ),
      NoteCalendar(:final skipped) when skipped.contains(key) => (
        'Missed',
        Icons.remove_rounded,
        CalendarCue.missed,
      ),
      final NoteCalendar tracker when !tracker.canMark(day) => (
        'Unavailable',
        Icons.remove_rounded,
        null,
      ),
      NoteCalendar(:final weeklyOff) when weeklyOff.contains(day.weekday) => (
        'Day off',
        Icons.remove_rounded,
        null,
      ),
      _ => ('Tap to mark', Icons.touch_app_outlined, null),
    };
    final canEdit = editable;
    final display = !canEdit && label.startsWith('Tap') ? 'Unmarked' : label;
    final color =
        cue?.color(theme.colorScheme) ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (cue != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            display,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }

  Widget _actions(CalendarEntry? item, CalendarRepeat? repeat, DateTime today) {
    final tracker = repeat?.tracker;
    final colors = Theme.of(context).colorScheme;
    PopupMenuEntry<_Action> action(
      _Action value,
      String label,
      IconData icon,
    ) => PopupMenuItem(
      value: value,
      height: 44,
      child: _menuLabel(label, icon, colors.onSurfaceVariant),
    );
    return _CalendarMenu<_Action>(
      tooltip: 'Calendar item actions',
      onSelected: (value) => _handleAction(value, item, repeat),
      items: [
        if (editable) action(_Action.edit, 'Edit item', Icons.edit_rounded),
        if (editable && item?.date != null && widget.onReminder != null)
          action(
            _Action.reminder,
            'Reminder',
            Icons.notifications_none_rounded,
          ),
        if (editable && tracker?.canCloseCycle(today) == true)
          action(_Action.close, 'Close cycle', Icons.task_alt_rounded),
        if (editable && tracker?.canUndoCycle == true)
          action(_Action.reopen, 'Reopen cycle', Icons.restore_rounded),
        if (editable && tracker != null)
          action(_Action.next, 'Start next cycle', Icons.restart_alt_rounded),
        if (tracker != null)
          action(
            _Action.history,
            tracker.history.isEmpty ? 'Cycle details' : 'Cycle history',
            Icons.history_rounded,
          ),
        if (item?.logged.isNotEmpty == true)
          action(_Action.history, 'Previous time log', Icons.history_rounded),
        if (editable)
          action(_Action.remove, 'Remove item', Icons.delete_outline_rounded),
      ],
      child: const SizedBox(
        width: 40,
        height: 44,
        child: Icon(Icons.more_horiz_rounded, size: 23),
      ),
    );
  }

  CalendarCue _cue(CalendarEntryKind kind) => switch (kind) {
    CalendarEntryKind.date => CalendarCue.event,
    CalendarEntryKind.range => CalendarCue.range,
    CalendarEntryKind.studyDays => CalendarCue.goal,
  };

  PopupMenuItem<T> _menuItem<T>(
    T value,
    String label,
    CalendarCue cue, {
    String? description,
    bool selected = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuItem(
      value: value,
      height: description == null ? 44 : 52,
      child: _menuLabel(
        label,
        cue.icon,
        cue.color(colors),
        description: description,
        selected: selected,
      ),
    );
  }

  Widget _menuLabel(
    String title,
    IconData icon,
    Color color, {
    String? description,
    bool selected = false,
  }) => Row(
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (description != null)
              Text(description, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
      if (selected) Icon(Icons.check_rounded, color: color, size: 18),
    ],
  );

  Widget _pill({
    required Color color,
    IconData? icon,
    required String label,
    bool dropdown = false,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .11),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: color),
            ),
          ),
          if (dropdown) ...[
            const SizedBox(width: 1),
            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: color),
          ],
        ],
      ),
    ),
  );

  Widget _details(
    CalendarEntry? item,
    MaterialLocalizations local,
    DateTime today,
  ) {
    if (item == null) return const Text('This item was removed.');
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(calendarEntrySummary(item, local, today)),
    );
  }

  Widget _history(NoteCalendar? tracker, MaterialLocalizations local) {
    if (tracker == null) {
      final item = _entry(entryId);
      if (item == null) return const Text('This item was removed.');
      return Column(
        children: [
          for (final day in item.logged.keys.toList()..sort())
            ListTile(
              dense: true,
              title: Text(local.formatMediumDate(day)),
              trailing: Text('${item.logged[day]} min'),
            ),
        ],
      );
    }
    var from = 0;
    final rows = <Widget>[];
    for (final cycle in tracker.history) {
      final start = local.formatShortDate(DateTime.parse(tracker.days[from]));
      from += cycle.received;
      final end = local.formatShortDate(DateTime.parse(tracker.days[from - 1]));
      rows.add(
        ListTile(
          title: Text('${cycle.received} completed'),
          subtitle: Text('$start – $end'),
        ),
      );
    }
    final date = tracker.start;
    final end = tracker.expectedEnd(clock.now());
    final locale = Localizations.localeOf(context).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (date != null)
          Text('Start date · ${local.formatMediumDate(DateTime.parse(date))}'),
        if (tracker.weeklyOff.isNotEmpty)
          Text(
            'Days off · ${tracker.weeklyOff.map((day) => DateFormat.EEEE(locale).format(DateTime(2024, 1, day))).join(', ')}',
          ),
        if (end != null)
          Text(
            '${tracker.plannedCycleClosed ? 'Last completed' : 'Expected end'} · ${local.formatMediumDate(end)}',
          ),
        if (editable && !tracker.plannedCycleClosed)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Tap a date to complete it, tap again to mark it missed, or tap a third time to clear it.',
            ),
          ),
        ...rows.reversed,
      ],
    );
  }

  Widget _removal(CalendarEntry? item, CalendarRepeat? repeat) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item?.title ?? repeat?.title ?? 'Calendar item'),
          FilledButton(
            onPressed: editable
                ? () {
                    if (repeat != null) {
                      _commit(calendar.removeRepeat(repeat.id));
                    }
                    if (item != null) _commit(calendar.removeEntry(item.id));
                    if (tracking?.id == (item?.id ?? repeat?.id)) {
                      tracking = null;
                    }
                    _navigate(_View.calendar);
                  }
                : null,
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

class _CalendarMenu<T> extends StatelessWidget {
  const _CalendarMenu({
    required this.tooltip,
    required this.items,
    required this.onSelected,
    required this.child,
  });

  final String tooltip;
  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<T>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      borderRadius: BorderRadius.circular(24),
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      color: colors.surfaceContainerHigh,
      constraints: const BoxConstraints(minWidth: 158, maxWidth: 230),
      popUpAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 185),
              reverseDuration: Duration(milliseconds: 120),
              curve: Curves.easeOutCubic,
            ),
      onSelected: onSelected,
      itemBuilder: (_) => items,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}
