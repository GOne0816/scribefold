import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_calendar.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/presentation/calendar_block.dart';
import 'package:scribefold/features/notes/presentation/block_drag_feedback.dart';
import 'package:scribefold/features/notes/presentation/block_drag_listener.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  final now = DateTime(2026, 11, 27);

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
        await tester.tap(find.byTooltip('Block type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Insert'));
        await tester.pumpAndSettle();
        final calendarType = find.byTooltip('Calendar');
        await tester.ensureVisible(calendarType);
        await tester.tap(calendarType);
        await tester.pumpAndSettle();

        final block = find.byType(CalendarBlock);
        expect(block, findsOneWidget);
        final date = MaterialLocalizations.of(tester.element(block))
            .formatFullDate(now);
        await tester.ensureVisible(find.byTooltip(date));
        await tester.tap(find.byTooltip(date));
        await tester.pumpAndSettle();
        expect(find.text('1 marked this month'), findsOneWidget);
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
