import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/calendar_entry.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_calendar.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/presentation/calendar_block.dart';
import 'package:scribefold/features/notes/presentation/calendar_month.dart';
import 'package:scribefold/features/notes/presentation/calendar_picker.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/notes/presentation/block_drag_feedback.dart';
import 'package:scribefold/features/notes/presentation/block_drag_listener.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  final now = DateTime(2026, 11, 27);

  test(
    'a pinned legacy Calendar with an empty tracking field reloads as Calendar',
    () {
      final existing = Note(
        title: 'Trip',
        blocks: [
          NoteBlock(
            kind: BlockKind.calendar,
            calendar: const NoteCalendar.empty().saveEntry(
              CalendarEntry(
                title: 'Train',
                date: DateTime(2026, 12, 8),
                studyDates: const [],
              ),
            ),
          ),
        ],
      );
      final raw = existing.toJson();
      final recovered = Note.fromJson(raw);
      expect(recovered.blocks.single.kind, BlockKind.calendar);
      expect(recovered.toJson(), raw);
      final pinned = recovered.copyWith(isPinned: true);
      final reloaded = Note.fromJson(firestoreNoteData(pinned));
      expect(reloaded.isPinned, isTrue);
      expect(reloaded.blocks.single.kind, BlockKind.calendar);
      expect(reloaded.blocks.single.calendar!.entries.single.title, 'Train');
      expect(
        reloaded.blocks.single.calendar!.entries.single.date,
        DateTime.utc(2026, 12, 8),
      );
    },
  );

  test('week start preference persists Sunday and Monday', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = CalendarWeekStartController(prefs);
    expect(prefs.getInt('calendar_week_start'), isNull);
    await first.set(1);
    expect(prefs.getInt('calendar_week_start'), 1);
    final monday = calendarWeekStart(DateTime(2026, 12, 4), 1);
    expect(monday, DateTime(2026, 11, 30));
    await first.set(0);
    expect(prefs.getInt('calendar_week_start'), 0);
    expect(calendarWeekStart(DateTime(2026, 12, 4), 0), DateTime(2026, 11, 29));
    first.dispose();
  });

  test('cycles count elapsed dates across months and keep the remainder', () {
    var calendar = const NoteCalendar.empty().configure('Meals', 26);
    for (var offset = -29; offset <= 2; offset++) {
      calendar = calendar.toggle(DateTime(2026, 11, 27 + offset));
    }
    expect(calendar.cycleCount(now), 30);
    final closed = calendar.closeCycle(now);
    expect(closed.settledCount, 26);
    expect(closed.cycleCount(now), 4);
    expect(closed.toggle(DateTime(2026, 10, 29)), same(closed));
    expect(closed.closeCycle(now), same(closed));
    expect(closed.undoCycle().days, calendar.days);
    expect(closed.undoCycle().cycleCount(now), 30);
  });

  test('14 marked meals stay in history when the 26-meal plan starts', () {
    final start = DateTime(2026, 12, 4);
    var old = const NoteCalendar.empty().configure('Tiffin', 14);
    for (var offset = 1; offset <= 14; offset++) {
      old = old.toggle(DateTime(2026, 12, 4 - offset));
    }
    final before = DateTime(2026, 12, 3);
    final next = old.plan('Tiffin', 26, start, [DateTime.sunday]);
    expect(next.days, old.days);
    expect(next.cycleCount(before), 0);
    expect(next.history.single.received, 14);
    expect(next.canMark(before), isFalse);
    expect(next.canUndoCycle, isFalse);
    expect(next.expectedEnd(before), DateTime(2027, 1, 2));
    final skipOfSunday = next.skip(DateTime(2026, 12, 6));
    expect(skipOfSunday.expectedEnd(before), DateTime(2027, 1, 2));
    final skipped = next.skip(DateTime(2026, 12, 8));
    expect(skipped.expectedEnd(before), DateTime(2027, 1, 4));
    expect(
      skipped.clearSkip(DateTime(2026, 12, 8)).expectedEnd(before),
      DateTime(2027, 1, 2),
    );
    final received = skipped.toggle(start);
    expect(received.cycleCount(start), 1);
    expect(received.expectedEnd(start), DateTime(2027, 1, 4));

    final wire = NoteBlock(
      kind: BlockKind.calendar,
      calendar: received,
    ).toJson();
    final restored = NoteBlock.fromJson(wire).calendar!;
    expect(restored.toDetails().toJson(), received.toDetails().toJson());
    expect(restored.history.single.received, 14);
    expect(restored.skipped, ['2026-12-08']);
    final markdown = noteMarkdown(
      Note(
        blocks: [NoteBlock(kind: BlockKind.calendar, calendar: restored)],
      ),
    );
    expect(markdown, contains('Cycle start: 2026-12-04'));
    expect(markdown, contains('Weekly days off: Sun'));
    expect(markdown, contains('Skipped dates: 2026-12-08'));
    expect(restored.expectedEnd(start), DateTime(2027, 1, 4));
  });

  test('a planned cycle closes after actual deliveries and can reopen', () {
    final start = DateTime(2026, 12, 4);
    final next = const NoteCalendar.empty().plan('Tiffin', 2, start, [
      DateTime.sunday,
    ]);
    final missed = DateTime(2026, 12, 5);
    final last = DateTime(2026, 12, 7);
    final one = next.toggle(start).skip(missed);
    expect(one.canCloseCycle(last), isFalse);
    final closed = one.toggle(last).closeCycle(last);
    expect(closed.plannedCycleClosed, isTrue);
    expect(closed.expectedEnd(last), last);
    expect(closed.canMark(DateTime(2026, 12, 8)), isFalse);
    expect(closed.undoCycle().canCloseCycle(last), isTrue);
    final rollover = closed.plan('Tiffin', 26, DateTime(2026, 12, 8), [
      DateTime.sunday,
    ]);
    expect(rollover.history.map((cycle) => cycle.received), [2]);
    expect(rollover.cycleCount(last), 0);
    expect(rollover.canUndoCycle, isFalse);
  });

  testWidgets(
    'configure the next cycle and skip a delivery from the calendar',
    (tester) async {
      await withClock(Clock.fixed(DateTime(2026, 12, 3)), () async {
        var calendar = const NoteCalendar.empty().configure('Tiffin', 14);
        for (var offset = 1; offset <= 14; offset++) {
          calendar = calendar.toggle(DateTime(2026, 12, 4 - offset));
        }
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return CalendarBlock(
                      calendar: calendar,
                      reorderIndex: 0,
                      onChanged: (next) => setState(() => calendar = next),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Choose calendar tracker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tiffin').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Calendar item actions'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Start next cycle'));
        await tester.tap(find.text('Start next cycle'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).last, '26');
        await tester.ensureVisible(find.text('Start date'));
        await tester.tap(find.text('Start date'));
        await tester.pumpAndSettle();
        final picker = find.byType(CalendarPickerDialog);
        expect(picker, findsOneWidget);
        await tester.tap(find.descendant(of: picker, matching: find.text('4')));
        await tester.tap(
          find.descendant(of: picker, matching: find.text('OK')),
        );
        await tester.pumpAndSettle();
        final sunday = find.widgetWithText(FilterChip, 'Sun');
        if (!tester.widget<FilterChip>(sunday).selected) {
          await tester.ensureVisible(sunday);
          await tester.tap(sunday);
          await tester.pumpAndSettle();
        }
        expect(tester.widget<FilterChip>(sunday).selected, isTrue);
        await tester.ensureVisible(find.text('Save'));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(calendar.title, 'Tiffin');
        expect(calendar.repeats.single.tracker.start, '2026-12-04');
        expect(calendar.repeats.single.tracker.history.single.received, 14);
        expect(find.text('0/26 done · 26 left'), findsOneWidget);
        await tester.tap(find.byTooltip('Next week'));
        await tester.pumpAndSettle();

        final local = MaterialLocalizations.of(
          tester.element(find.byType(CalendarBlock)),
        );
        final futureDay = find.byTooltip(
          local.formatFullDate(DateTime(2026, 12, 8)),
        );
        await tester.tap(futureDay);
        await tester.pumpAndSettle();
        expect(calendar.repeats.single.tracker.days, contains('2026-12-08'));
        expect(calendar.repeats.single.tracker.skipped, isEmpty);
        expect(find.text('1/26 done · 25 left'), findsOneWidget);
        await tester.tap(futureDay);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(calendar.repeats.single.tracker.skipped, ['2026-12-08']);
        expect(find.text('0/26 done · 26 left'), findsOneWidget);
        expect(
          calendar.repeats.single.tracker.expectedEnd(DateTime(2026, 12, 3)),
          DateTime(2027, 1, 4),
        );
        await tester.tap(find.byTooltip('Calendar item actions'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Cycle history'));
        await tester.tap(find.text('Cycle history'));
        await tester.pumpAndSettle();
        expect(find.text('14 completed'), findsOneWidget);
      });
    },
  );

  test(
    'a generic Calendar round trips through the existing Details format',
    () {
      final data = const NoteCalendar.empty()
          .configure('Gym', null)
          .toggle(now)
          .toggle(DateTime(2027, 1, 2));
      final block = NoteBlock(kind: BlockKind.calendar, calendar: data);
      final wire = block.toJson();
      expect(wire['kind'], 'details');
      // Model the older app reading and re-saving the known Details payload.
      wire['details'] = NoteDetails.fromJson(
        Map<String, dynamic>.from(wire['details'] as Map),
      ).toJson();
      final parsed = NoteBlock.fromJson(wire);
      expect(parsed.kind, BlockKind.calendar);
      expect(parsed.calendar!.days, ['2026-11-27', '2027-01-02']);
      expect(parsed.calendar!.cycleSize, isNull);
      final note = Note(blocks: [parsed]);
      expect(note.isEmpty, isFalse);
      expect(noteMarkdown(note), contains('- 2026-11-27'));
      final template = NoteTemplate.capture(note, 'Gym tracker');
      expect(template.instantiate().blocks.single.calendar!.days, isEmpty);
    },
  );

  test(
    'previous tiffin data can be read as a calendar with a 26-day cycle',
    () {
      final imported = NoteCalendar.fromTiffinPreview(
        '{"dates":["2026-11-27"],"payments":[]}',
      );
      expect(imported?.title, 'Tiffin');
      expect(imported?.cycleSize, 26);
      expect(imported?.days, ['2026-11-27']);
    },
  );

  test('calendar items and cycle data share one round-trippable block', () {
    final today = DateTime(2026, 12, 3, 23);
    final exam = CalendarEntry(
      title: 'Physics exam',
      date: DateTime(2026, 12, 9),
    );
    final stay = CalendarEntry(
      title: 'Stay with family',
      date: DateTime(2026, 12, 31),
      end: DateTime(2027, 1, 3),
    );
    final study = CalendarEntry(
      title: 'Physics revision',
      date: DateTime(2026, 12, 5),
      goalDays: 3,
      goalMinutes: 300,
      logged: {DateTime.utc(2026, 12, 3): 60, DateTime.utc(2026, 12, 2): 45},
    ).toggleStudyDate(DateTime(2026, 12, 4));
    final calendar = const NoteCalendar.empty()
        .plan('December', 26, DateTime(2026, 12, 4), [DateTime.sunday])
        .saveEntry(exam)
        .saveEntry(stay)
        .saveEntry(study)
        .skip(DateTime(2026, 12, 8));
    final wire = NoteBlock(
      kind: BlockKind.calendar,
      calendar: calendar,
    ).toJson();
    final restored = NoteBlock.fromJson(wire);
    final items = restored.calendar!.entries;
    expect(restored.copyText, contains('Physics exam'));
    expect(restored.calendar!.expectedEnd(today), DateTime(2027, 1, 4));
    expect(calendarDaysBetween(today, items.first.date!), 6);
    expect(items[1].durationDays, 4);
    expect(items[1].includes(DateTime(2027, 1, 2)), isTrue);
    expect(items[1].includes(DateTime(2027, 1, 4)), isFalse);
    expect(items.last.loggedMinutes, 105);
    expect(items.last.studyDates.length, 3);
    expect(items.last.canSchedule(DateTime(2026, 12, 5)), isFalse);
    final corrected = items.last.toggleStudyDate(today);
    expect(
      restored.calendar!.saveEntry(corrected).entries.last.studyDates.length,
      2,
    );
    expect(corrected.loggedMinutes, 105);
    final oldItem = <String, Object>{
      'id': 'legacy',
      'title': 'Previous topic',
      'goal': 120,
      'logged': {'2026-12-02': 55},
    };
    final legacy = CalendarEntry.fromJson(oldItem);
    expect(legacy.toJson(), oldItem);
    expect(legacy.kind, CalendarEntryKind.studyDays);
    expect(legacy.goalDays, isNull);
    expect(legacy.studyDates.single, DateTime.utc(2026, 12, 2));
    final legacyBlock = NoteBlock(
      kind: BlockKind.calendar,
      calendar: const NoteCalendar.empty().saveEntry(legacy),
    );
    final revision = NoteRevision.capture(
      Note(blocks: [legacyBlock]),
      DateTime(2026, 12, 3).millisecondsSinceEpoch,
      RevisionReason.automatic,
    );
    final restoredRevision = NoteRevision.fromJson(revision.toJson());
    expect(restoredRevision.contentHash, revision.contentHash);
    expect(restored.calendar!.removeEntry(exam.id).entries.length, 2);
    final markdown = noteMarkdown(Note(blocks: [restored]));
    expect(markdown, contains('Physics exam · 2026-12-09'));
    expect(markdown, contains('2026-12-31 – 2027-01-03'));
    expect(markdown, contains('3/3 planned days'));
    expect(markdown, contains('105/300 previous minutes'));
  });

  testWidgets(
    'shared dates use an overlap shade and matching marker geometry',
    (tester) async {
      final month = DateTime(2026, 12);
      DateTime date(int day) => DateTime(2026, 12, day);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CalendarMonth(
              month: month,
              today: date(3),
              rangeItems: [
                CalendarEntry(
                  title: 'First stay',
                  date: date(8),
                  end: date(11),
                ),
                CalendarEntry(
                  title: 'Second stay',
                  date: date(10),
                  end: date(13),
                ),
              ],
              selectedDate: date(8),
              marked: const {'2026-12-09'},
              missed: const {},
              weeklyOff: const {},
              onTap: (_) {},
              onMove: (_) {},
            ),
          ),
        ),
      );
      Finder range(int day) =>
          find.byKey(ValueKey('calendar-range-${calendarDateKey(date(day))}'));
      Finder selection(int day) => find.byKey(
        ValueKey('calendar-selection-${calendarDateKey(date(day))}'),
      );
      BoxDecoration band(int day) =>
          tester.widget<DecoratedBox>(range(day)).decoration as BoxDecoration;
      BoxDecoration marker(int day) =>
          tester.widget<AnimatedContainer>(selection(day)).decoration!
              as BoxDecoration;

      expect(band(8).color, isNot(band(10).color));
      expect(band(10).color, band(11).color);
      expect(band(12).color, band(8).color);
      expect(
        tester.getRect(range(8)).left,
        closeTo(tester.getRect(selection(8)).left, 0.01),
      );
      expect(
        tester.getSize(range(8)).height,
        tester.getSize(selection(8)).height,
      );
      expect(tester.getSize(selection(8)), tester.getSize(selection(9)));
      expect(
        (band(8).borderRadius as BorderRadiusDirectional).topStart,
        (marker(8).borderRadius as BorderRadius).topLeft,
      );
      expect(marker(8).borderRadius, marker(9).borderRadius);
      expect(marker(8).color, isNull);
      expect(marker(8).border, isNotNull);
      expect(marker(9).color, isNotNull);
      expect(marker(9).border, isNull);
    },
  );

  testWidgets(
    'the week agenda shows dots, filters dates, and preserves its selection across views',
    (tester) async {
      await withClock(Clock.fixed(DateTime(2026, 12, 31)), () async {
        final calendar = const NoteCalendar.empty()
            .saveEntry(
              CalendarEntry(
                title: 'Year-end review',
                date: DateTime(2026, 12, 31),
              ),
            )
            .saveEntry(
              CalendarEntry(title: 'Train', date: DateTime(2027, 1, 2)),
            )
            .saveEntry(CalendarEntry(title: 'Daily drawing', goalDays: 7));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CalendarBlock(calendar: calendar, reorderIndex: 0),
              ),
            ),
          ),
        );
        final week = find.byType(CalendarWeek);
        final local = MaterialLocalizations.of(tester.element(week));
        expect(week, findsOneWidget);
        expect(find.byType(CalendarMonth), findsNothing);
        expect(
          find.byKey(const ValueKey('calendar-dot-2026-12-31')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('calendar-dot-2027-01-02')),
          findsOneWidget,
        );
        expect(find.text('Year-end review'), findsOneWidget);
        expect(find.text('Train'), findsNothing);

        final januarySecond = find.byTooltip(
          local.formatFullDate(DateTime(2027, 1, 2)),
        );
        await tester.tap(januarySecond);
        await tester.pumpAndSettle();
        expect(find.text('Year-end review'), findsNothing);
        expect(find.text('Train'), findsOneWidget);
        expect(
          find.text(local.formatMediumDate(DateTime(2027, 1, 2))),
          findsNothing,
        );
        final track = find.byTooltip('Choose calendar tracker');
        final trackBounds = tester.getRect(track);
        final weekBounds = tester.getRect(week);
        expect(trackBounds.bottom, lessThanOrEqualTo(weekBounds.top));
        final trainBadge = find.widgetWithText(TextButton, 'Train');
        expect(
          tester.getRect(trainBadge).top,
          greaterThanOrEqualTo(weekBounds.bottom),
        );
        await tester.tap(find.byTooltip('Show month'));
        await tester.pumpAndSettle();
        expect(find.byType(CalendarMonth), findsOneWidget);
        expect(find.text('Train'), findsOneWidget);
        await tester.tap(find.byTooltip('Hide month'));
        await tester.pumpAndSettle();
        expect(week, findsOneWidget);
        expect(find.text('Train'), findsOneWidget);

        await tester.fling(week, const Offset(-280, 0), 700);
        await tester.pumpAndSettle();
        expect(januarySecond, findsNothing);
        expect(find.text('Choose a date'), findsNothing);
        expect(find.text('Train'), findsNothing);
        expect(
          tester.getRect(find.byType(CalendarBlock)).bottom -
              tester.getRect(week).bottom,
          lessThan(12),
        );
        await tester.tap(find.byTooltip('Previous week'));
        await tester.pumpAndSettle();
        expect(find.text('Train'), findsOneWidget);
        await tester.tap(find.byTooltip('Choose calendar tracker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Daily drawing'));
        await tester.pumpAndSettle();
        expect(find.byType(CalendarWeek), findsOneWidget);
        expect(find.byType(CalendarMonth), findsNothing);
        expect(find.byTooltip('All items'), findsNothing);
        expect(find.text('Daily drawing'), findsOneWidget);
        final badgeBounds = tester.getRect(trainBadge);
        final progressBounds = tester.getRect(
          find.text('0/7 planned · 7 left'),
        );
        expect(progressBounds.left, greaterThanOrEqualTo(badgeBounds.right));
        expect(
          progressBounds.center.dy,
          inInclusiveRange(badgeBounds.top, badgeBounds.bottom),
        );
      });
    },
  );

  testWidgets('one calendar shows items and tracks the chosen goal or cycle', (
    tester,
  ) async {
    await withClock(Clock.fixed(DateTime(2026, 12, 3)), () async {
      tester.view.physicalSize = const Size(390, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calendar = const NoteCalendar.empty();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => CalendarBlock(
                  calendar: calendar,
                  reorderIndex: 0,
                  onChanged: (next) => setState(() => calendar = next),
                ),
              ),
            ),
          ),
        ),
      );

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Calendar layout must render after each action.',
        );
      }

      Future<void> back() => tap(find.byTooltip('Back to calendar'));

      Future<void> add(String kind) async {
        await tap(find.byTooltip('Add calendar item'));
        await tap(find.text(kind));
      }

      Finder dialogText(Type type, String text) =>
          find.descendant(of: find.byType(type), matching: find.text(text));

      final local = MaterialLocalizations.of(
        tester.element(find.byType(CalendarBlock)),
      );
      Finder day(int value) =>
          find.byTooltip(local.formatFullDate(DateTime(2026, 12, value)));

      await add('Event');
      await tester.enterText(
        find.byType(TextFormField).first,
        'Train to Delhi',
      );
      await tap(find.text('Event date'));
      await tap(dialogText(CalendarPickerDialog, '8'));
      await tap(dialogText(CalendarPickerDialog, 'OK'));
      await tap(find.text('Save'));
      expect(find.text('Train to Delhi'), findsOneWidget);
      expect(day(8), findsOneWidget);
      expect(find.byType(CalendarWeek), findsOneWidget);
      expect(find.byType(CalendarMonth), findsNothing);

      await add('Date range');
      await tester.enterText(find.byType(TextFormField).first, 'Delhi stay');
      await tap(find.text('Choose dates'));
      await tap(dialogText(CalendarPickerDialog, '8').hitTestable().first);
      await tap(dialogText(CalendarPickerDialog, '11').hitTestable().first);
      await tap(dialogText(CalendarPickerDialog, 'Save'));
      await tap(find.text('Save'));
      expect(find.textContaining('4 days · 3 nights'), findsNothing);
      expect(
        find.byKey(const ValueKey('calendar-range-2026-12-08')),
        findsOneWidget,
      );
      final reveal = find.byKey(const ValueKey('calendar-month-reveal'));
      final startHeight = tester.getSize(reveal).height;
      await tester.tap(find.byTooltip('Show month'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final midpoint = tester.getSize(reveal).height;
      await tester.pumpAndSettle();
      expect(midpoint, greaterThan(startHeight));
      expect(midpoint, lessThan(tester.getSize(reveal).height));
      final start = find.byKey(const ValueKey('calendar-range-2026-12-08'));
      final middle = find.byKey(const ValueKey('calendar-range-2026-12-09'));
      final end = find.byKey(const ValueKey('calendar-range-2026-12-11'));
      BorderRadiusDirectional corners(Finder finder) =>
          (tester.widget<DecoratedBox>(finder).decoration as BoxDecoration)
                  .borderRadius!
              as BorderRadiusDirectional;
      expect(
        corners(start).topStart,
        const Radius.circular(CalendarMonth.markerRadius),
      );
      expect(corners(middle).topStart, Radius.zero);
      expect(corners(middle).topEnd, Radius.zero);
      expect(
        corners(end).topEnd,
        const Radius.circular(CalendarMonth.markerRadius),
      );
      expect(
        find.byKey(const ValueKey('calendar-dot-2026-12-08')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('calendar-dot-2026-12-09')),
        findsNothing,
      );
      await tap(day(8));
      expect(find.text('Train to Delhi'), findsOneWidget);
      expect(find.text('Delhi stay'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      final row = find.widgetWithText(TextButton, 'Train to Delhi');
      final node = tester.getSemantics(row);
      expect(node.label, contains('Train to Delhi'));
      expect(node.rect.height, closeTo(tester.getSize(row).height, 0.01));
      semantics.dispose();
      expect(find.byType(BottomSheet), findsNothing);
      await tap(find.text('Train to Delhi'));
      expect(day(8), findsNothing);
      expect(find.textContaining('5 days left'), findsOneWidget);
      await tap(find.byTooltip('Calendar item actions'));
      expect(find.text('Edit item'), findsOneWidget);
      expect(find.text('Remove item'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-range-2026-12-08')),
        findsNothing,
      );
      await back();
      expect(find.byType(CalendarMonth), findsOneWidget);
      expect(find.byTooltip('All items'), findsNothing);

      await add('Day goal');
      await tester.enterText(find.byType(TextFormField).first, 'Python');
      await tester.enterText(find.byType(TextFormField).last, '3');
      await tap(find.text('Save'));
      for (final date in [3, 4, 5]) {
        await tap(day(date));
      }
      expect(calendar.entries.last.studyDates.length, 3);
      expect(calendar.entries.last.canSchedule(DateTime(2026, 12, 6)), isFalse);
      await tap(day(4));
      expect(calendar.entries.last.studyDates.length, 2);
      expect(find.text('2/3 planned · 1 left'), findsOneWidget);
      expect(find.text('Tap to plan'), findsOneWidget);
      expect(find.byType(CalendarMonth), findsOneWidget);

      await add('Repeating cycle');
      await tester.enterText(find.byType(TextFormField).first, 'Tiffin');
      await tester.enterText(find.byType(TextFormField).last, '26');
      await tap(find.text('Save'));
      expect(calendar.title, 'Calendar');
      expect(find.text('0/26 done · 26 left'), findsOneWidget);
      final date = day(3);
      await tester.ensureVisible(date);
      final rect = tester.getRect(date);
      expect(rect.height, greaterThanOrEqualTo(44));
      final edge = rect.topLeft + const Offset(2, 2);
      await tester.tapAt(edge);
      expect(calendar.repeats.first.tracker.days, ['2026-12-03']);
      await tester.tapAt(edge);
      expect(calendar.repeats.first.tracker.days, isEmpty);
      expect(calendar.repeats.first.tracker.skipped, ['2026-12-03']);
      await tester.tapAt(edge);
      await tester.pumpAndSettle();
      expect(calendar.repeats.first.tracker.skipped, isEmpty);
      expect(find.byType(Dialog), findsNothing);
      await add('Repeating cycle');
      await tester.enterText(find.byType(TextFormField).first, 'Workout');
      await tester.enterText(find.byType(TextFormField).last, '4');
      await tap(find.text('Save'));
      await tap(date);
      expect(calendar.repeats.last.tracker.days, ['2026-12-03']);
      expect(calendar.repeats.first.tracker.days, isEmpty);
      expect(calendar.repeats.map((item) => item.title), ['Tiffin', 'Workout']);
      await tap(find.byTooltip('Choose calendar tracker'));
      await tap(find.text('Calendar overview'));
      expect(find.byType(CalendarMonth), findsOneWidget);
      expect(
        find.byKey(const ValueKey('calendar-goal-2026-12-03')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('calendar-cycle-2026-12-03')),
        findsOneWidget,
      );
      final before = calendar;
      await tester.longPress(date);
      await tester.pumpAndSettle();
      expect(identical(calendar, before), isTrue);
      expect(
        find.text(local.formatFullDate(DateTime(2026, 12, 3))),
        findsNothing,
      );
      await tap(date);
      expect(identical(calendar, before), isTrue);
      expect(find.byTooltip('Rename calendar'), findsNothing);
      final restored = NoteCalendar.fromDetails(calendar.toDetails())!;
      expect(restored.repeats.first.title, 'Tiffin');
      expect(restored.repeats.last.tracker.days, ['2026-12-03']);
      expect(restored.entries.last.studyDates.length, 2);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'Calendar dates autosave and holding the title reorders the block',
    (tester) async {
      await withClock(Clock.fixed(now), () async {
        tester.view.physicalSize = const Size(390, 940);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'welcomed': true});
        final store = MemoryLocalStore();
        final container = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            preferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final notes = container.read(notesProvider.notifier);
        final following = NoteBlock.text('Following text');
        await notes.put(
          Note(title: 'Training', blocks: [NoteBlock(), following]),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NexaApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Tiffin calendar'), findsNothing);
        await tester.tap(find.text('Training'));
        await tester.pumpAndSettle();
        tester
            .widget<q.QuillEditor>(find.byType(q.QuillEditor).first)
            .focusNode
            .requestFocus();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add content to note'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Insert'));
        await tester.pumpAndSettle();
        final calendarType = find.byTooltip('Calendar');
        await tester.ensureVisible(calendarType);
        await tester.tap(calendarType);
        await tester.pumpAndSettle();

        final block = find.byType(CalendarBlock);
        expect(block, findsOneWidget);
        expect(tester.getSize(block).height, lessThan(220));
        expect(find.byType(CalendarWeek), findsOneWidget);
        await tester.tap(find.byTooltip('Show month'));
        await tester.pumpAndSettle();
        final date = MaterialLocalizations.of(tester.element(block))
            .formatFullDate(now);
        await tester.ensureVisible(find.byTooltip(date));
        await tester.tap(find.byTooltip(date));
        await tester.pumpAndSettle();
        final mark = find.byTooltip('Mark day');
        await tester.ensureVisible(mark);
        await tester.tap(mark);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Clear mark'), findsOneWidget);
        expect(
          container.read(notesProvider).single.blocks.first.calendar!.days,
          ['2026-11-27'],
        );

        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(
          container.read(notesProvider).single.blocks.first.calendar!.days,
          isEmpty,
        );

        final hide = find.byTooltip('Hide month');
        if (hide.evaluate().isNotEmpty) {
          await tester.tap(hide);
          await tester.pumpAndSettle();
        }
        final title = container
            .read(notesProvider)
            .single
            .blocks
            .first
            .calendar!
            .title;
        final handle = find.descendant(of: block, matching: find.text(title));
        expect(
          find.ancestor(of: handle, matching: find.byType(BlockDragListener)),
          findsOneWidget,
        );
        for (final axis in [BlockDragAxis.horizontal, BlockDragAxis.vertical]) {
          final drag = await tester.startGesture(tester.getCenter(handle));
          await tester.pump(const Duration(milliseconds: 700));
          final horizontal = axis == BlockDragAxis.horizontal;
          await drag.moveBy(
            horizontal ? const Offset(-26, 0) : const Offset(0, 26),
          );
          await tester.pump();
          final feedback = find.byType(BlockDragFeedback);
          BlockDragAxis currentAxis() =>
              tester.widget<BlockDragFeedback>(feedback).motion.value.axis;
          final moving = find.descendant(
            of: feedback,
            matching: find.byType(CalendarBlock),
          );
          final start = tester.getTopLeft(moving);
          expect(currentAxis(), axis);
          await drag.moveBy(
            horizontal ? const Offset(0, 70) : const Offset(65, 0),
          );
          await tester.pump();
          final end = tester.getTopLeft(moving);
          expect(currentAxis(), axis);
          expect(
            horizontal ? end.dy : end.dx,
            closeTo(horizontal ? start.dy : start.dx, 1),
          );
          await drag.up();
          await tester.pumpAndSettle();
        }

        final after = find.byKey(ValueKey('block-surface-${following.id}'));
        final drag = await tester.startGesture(tester.getCenter(handle));
        await tester.pump(const Duration(milliseconds: 700));
        await drag.moveTo(tester.getBottomLeft(after) + const Offset(90, 72));
        await tester.pump(const Duration(milliseconds: 280));
        await drag.up();
        await tester.pumpAndSettle();
        expect(notes.notes.single.blocks.first.id, following.id);
        expect(notes.notes.single.blocks.last.kind, BlockKind.calendar);
        expect(tester.takeException(), isNull);
      });
    },
  );
}
