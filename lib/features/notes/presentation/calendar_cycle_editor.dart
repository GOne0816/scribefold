import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/note_calendar.dart';
import 'calendar_input.dart';
import 'calendar_picker.dart';
import 'editor_field_focus.dart';

class CalendarCycleEditor extends StatefulWidget {
  const CalendarCycleEditor({
    super.key,
    this.tracker,
    required this.nextCycle,
    required this.weekStartsOn,
    required this.onSave,
    this.onFieldFocus,
  });

  final NoteCalendar? tracker;
  final bool nextCycle;
  final int weekStartsOn;
  final ValueChanged<NoteCalendar> onSave;
  final EditorFieldFocus? onFieldFocus;

  @override
  State<CalendarCycleEditor> createState() => _CalendarCycleEditorState();
}

class _CalendarCycleEditorState extends State<CalendarCycleEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.tracker?.title);
  late final size = TextEditingController(
    text: widget.tracker?.cycleSize?.toString(),
  );
  late final off = {...?widget.tracker?.weeklyOff};
  late DateTime? start = _initialStart();
  bool get closed =>
      widget.tracker?.plannedCycleClosed == true && !widget.nextCycle;

  DateTime _after(DateTime date) =>
      DateTime(date.year, date.month, date.day + 1);

  DateTime _earliest() {
    final tracker = widget.tracker;
    if (tracker == null) return DateTime(NoteCalendar.firstYear);
    final boundaries = [
      if (tracker.settledThrough != null) tracker.settledThrough!,
      if (widget.nextCycle && tracker.start != null) tracker.start!,
    ]..sort();
    return boundaries.isEmpty
        ? DateTime(NoteCalendar.firstYear)
        : _after(DateTime.parse(boundaries.last));
  }

  DateTime? _initialStart() {
    final tracker = widget.tracker;
    final now = clock.now();
    if (tracker == null) return now;
    if (!widget.nextCycle) {
      return tracker.start == null ? null : DateTime.parse(tracker.start!);
    }
    final latest = tracker.days
        .where((key) => key.compareTo(calendarDateKey(now)) <= 0)
        .lastOrNull;
    final proposed = latest == null ? now : _after(DateTime.parse(latest));
    final earliest = _earliest();
    return proposed.isBefore(earliest) ? earliest : proposed;
  }

  Future<void> _pick() async {
    final earliest = _earliest();
    final last = DateTime(NoteCalendar.lastYear, 12, 31);
    if (earliest.isAfter(last)) return;
    var initial = start ?? clock.now();
    if (initial.isBefore(earliest)) initial = earliest;
    if (initial.isAfter(last)) initial = last;
    final result = await pickCalendarDates(
      context,
      initial: initial,
      first: earliest,
      last: last,
      weekStartsOn: widget.weekStartsOn,
    );
    if (mounted && result != null) setState(() => start = result.start);
  }

  void _save() {
    if (!form.currentState!.validate()) return;
    final tracker = widget.tracker ?? const NoteCalendar.empty();
    final count = int.parse(size.text);
    final day = start;
    if (day != null && day.year > NoteCalendar.lastYear) return;
    widget.onSave(
      day == null || closed
          ? tracker.configure(title.text, count)
          : tracker.plan(title.text, count, day, off.toList()),
    );
  }

  @override
  void dispose() {
    title.dispose();
    size.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CalendarInput(
            controller: title,
            onFieldFocus: widget.onFieldFocus,
            textInputAction: TextInputAction.next,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Cycle name',
              counterText: '',
            ),
            validator: (value) =>
                value!.trim().isEmpty ? 'Enter a name.' : null,
          ),
          CalendarInput(
            controller: size,
            enabled: !closed,
            onFieldFocus: widget.onFieldFocus,
            onSubmitted: _save,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Days to complete'),
            validator: (value) {
              final count = int.tryParse(value ?? '') ?? 0;
              return count < 1 || count > NoteCalendar.maxCycle
                  ? 'Enter 1–${NoteCalendar.maxCycle} days.'
                  : null;
            },
          ),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Start date'),
            subtitle: start == null
                ? const Text('Choose when the cycle begins')
                : Text(local.formatMediumDate(start!)),
            trailing: const Icon(Icons.event_outlined),
            onTap: closed ? null : _pick,
          ),
          if (start != null) ...[
            const Padding(
              padding: EdgeInsets.only(top: 8, bottom: 4),
              child: Text('Weekly days off'),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                  FilterChip(
                    label: Text(
                      const [
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ][day - 1],
                    ),
                    selected: off.contains(day),
                    onSelected: closed
                        ? null
                        : (selected) => setState(() {
                            if (selected && off.length < 6) {
                              off.add(day);
                            }
                            if (!selected) off.remove(day);
                          }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
    );
  }
}
