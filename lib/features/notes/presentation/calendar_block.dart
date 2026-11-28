import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/note_calendar.dart';
import 'block_drag_listener.dart';

class CalendarBlock extends StatefulWidget {
  const CalendarBlock({
    super.key,
    required this.calendar,
    required this.reorderIndex,
    this.previousTiffin,
    this.onChanged,
  });

  final NoteCalendar calendar;
  final int reorderIndex;
  final NoteCalendar? previousTiffin;
  final ValueChanged<NoteCalendar>? onChanged;

  @override
  State<CalendarBlock> createState() => _CalendarBlockState();
}

class _CalendarBlockState extends State<CalendarBlock> {
  late DateTime month;

  @override
  void initState() {
    super.initState();
    final now = clock.now();
    month = DateTime(now.year, now.month);
  }

  void moveMonth(int offset) {
    setState(() => month = DateTime(month.year, month.month + offset));
  }

  Future<void> settings() async {
    final next = await showDialog<NoteCalendar>(
      context: context,
      builder: (_) => _CalendarSettings(
        calendar: widget.calendar,
        previousTiffin: widget.previousTiffin,
      ),
    );
    if (mounted && next != null) widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final calendar = widget.calendar;
    final update = widget.onChanged;
    final now = clock.now();
    final size = calendar.cycleSize;
    final progress = calendar.cycleCount(now);
    final local = MaterialLocalizations.of(context);
    final monthKey = calendarDateKey(month).substring(0, 7);
    final daysThisMonth = calendar.days
        .where((day) => day.startsWith(monthKey))
        .toSet();
    final weekday = local.firstDayOfWeekIndex;
    final offset = (month.weekday % 7 - weekday) % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final rowCount = (offset + days + 6) ~/ 7;
    final today = calendarDateKey(now);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: BlockDragListener(
                    index: widget.reorderIndex,
                    enabled: update != null,
                    child: ColoredBox(
                      color: Colors.transparent,
                      child: Row(
                        children: [
                          if (update != null)
                            Tooltip(
                              message: 'Drag calendar block',
                              triggerMode: TooltipTriggerMode.manual,
                              child: SizedBox.square(
                                dimension: 44,
                                child: Icon(
                                  Icons.drag_indicator,
                                  color: colors.onSurfaceVariant,
                                  size: 18,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              calendar.title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (update != null)
                  IconButton(
                    tooltip: 'Calendar settings',
                    onPressed: settings,
                    icon: const Icon(Icons.tune_rounded, size: 20),
                  ),
              ],
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      local.formatMonthYear(month),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous calendar month',
                    onPressed:
                        month.year == NoteCalendar.firstYear && month.month == 1
                        ? null
                        : () => moveMonth(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: 'Next calendar month',
                    onPressed:
                        month.year == NoteCalendar.lastYear && month.month == 12
                        ? null
                        : () => moveMonth(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
            Table(
              children: [
                TableRow(
                  children: List.generate(
                    7,
                    (i) => Center(
                      child: Text(
                        local.narrowWeekdays[(weekday + i) % 7],
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
                ),
                for (var row = 0; row < rowCount; row++)
                  TableRow(
                    children: List.generate(7, (col) {
                      final day = 1 + row * 7 + col - offset;
                      if (day < 1 || day > days) {
                        return const SizedBox(height: 40);
                      }
                      final date = DateTime(month.year, month.month, day);
                      final key = calendarDateKey(date);
                      final marked = daysThisMonth.contains(key);
                      final settled = calendar.isSettled(key);
                      final enabled = update != null && !settled;
                      final label = local.formatFullDate(date);
                      return Tooltip(
                        message: label,
                        child: Semantics(
                          label: label,
                          value: settled
                              ? (marked ? 'Cycle closed' : 'Closed period')
                              : marked
                              ? 'Marked'
                              : 'Unmarked',
                          button: enabled,
                          selected: marked,
                          excludeSemantics: true,
                          onTap: enabled
                              ? () => update(calendar.toggle(date))
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Material(
                              color: marked
                                  ? colors.primaryContainer
                                  : Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(7),
                                side: today == key
                                    ? BorderSide(color: colors.primary)
                                    : BorderSide.none,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: enabled
                                    ? () => update(calendar.toggle(date))
                                    : null,
                                child: SizedBox(
                                  height: 36,
                                  child: Center(
                                    child: settled && marked
                                        ? Icon(
                                            Icons.check_rounded,
                                            size: 15,
                                            color: colors.onPrimaryContainer,
                                          )
                                        : Text(
                                            '$day',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: marked
                                                      ? colors
                                                            .onPrimaryContainer
                                                      : colors.onSurface,
                                                ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: Text(
                '${daysThisMonth.length} marked this month${size == null ? '' : ' · $progress / $size in cycle'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            if (size != null &&
                update != null &&
                (calendar.canCloseCycle(now) ||
                    calendar.completions.isNotEmpty))
              Wrap(
                children: [
                  if (calendar.canCloseCycle(now))
                    TextButton(
                      onPressed: () => update(calendar.closeCycle(now)),
                      child: const Text('Close cycle'),
                    ),
                  if (calendar.completions.isNotEmpty)
                    TextButton(
                      onPressed: () => update(calendar.undoCycle()),
                      child: const Text('Reopen last cycle'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CalendarSettings extends StatefulWidget {
  const _CalendarSettings({required this.calendar, this.previousTiffin});

  final NoteCalendar calendar;
  final NoteCalendar? previousTiffin;

  @override
  State<_CalendarSettings> createState() => _CalendarSettingsState();
}

class _CalendarSettingsState extends State<_CalendarSettings> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.calendar.title);
  late final size = TextEditingController(
    text: widget.calendar.cycleSize?.toString() ?? '',
  );

  @override
  void dispose() {
    title.dispose();
    size.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Calendar settings'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Calendar name'),
            ),
            TextFormField(
              controller: size,
              enabled: widget.calendar.completions.isEmpty,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Marked days per cycle (optional)',
              ),
              validator: (value) {
                if (value == null || value.isEmpty) return null;
                final count = int.tryParse(value);
                return count == null ||
                        count < 1 ||
                        count > NoteCalendar.maxCycle
                    ? 'Enter 1–${NoteCalendar.maxCycle}'
                    : null;
              },
            ),
            const SizedBox(height: 8),
            Text(
              widget.calendar.completions.isEmpty
                  ? 'Leave blank for a regular calendar. Set a number to group marked days across months. Future days count when they arrive.'
                  : 'Reopen closed cycles before changing their size.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (widget.previousTiffin != null &&
                widget.calendar.days.isEmpty) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(context, widget.previousTiffin),
                child: const Text('Copy dates from Tiffin preview'),
              ),
              const Text('Imported dates become part of this note.'),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(
              context,
              widget.calendar.configure(title.text, int.tryParse(size.text)),
            );
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}
