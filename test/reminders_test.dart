import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/calendar_entry.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_calendar.dart';
import 'package:scribefold/features/notes/presentation/library_sheet_frame.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/reminders/application/reminder_service.dart';
import 'package:scribefold/features/reminders/domain/note_reminder.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/main.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

class FixtureReminders extends ReminderService {
  @override
  bool get available => true;

  final records = <String, NoteReminder>{};
  ({String owner, String note})? opened;
  VoidCallback? onOpened, onSchedulesChanged;
  final notificationText = <String, Map<String, String>>{};
  bool allow = true;

  @override
  void listen(VoidCallback? onOpened, {VoidCallback? onSchedulesChanged}) {
    this.onOpened = onOpened;
    this.onSchedulesChanged = onSchedulesChanged;
  }

  @override
  Future<List<String>> scheduledNotes(String owner) async => [];

  @override
  Future<({String owner, String note})?> takeOpened() async {
    final value = opened;
    opened = null;
    return value;
  }

  @override
  Future<bool> permission() async => allow;

  @override
  Future<List<NoteReminder>> list(String owner, String note) async =>
      records.values.toList();

  @override
  Future<void> save(
    String owner,
    String note,
    String item,
    DateTime when, {
    Map<String, String> text = const {},
  }) async {
    records[item] = NoteReminder(item, when);
    notificationText[item] = text;
  }

  @override
  Future<void> cancel(String owner, String note, String item) async {
    records.remove(item);
  }

  @override
  Future<void> reconcile(String owner, Note? before, Note after) async {}
}

void main() {
  testWidgetsAtFixedTime(
    'Reminders include titles and clear delivered schedules while the sheet is open',
    (t) async {
      SharedPreferences.setMockInitialValues({'welcomed': true});
      final reminders = FixtureReminders();
      final entry = CalendarEntry(
        id: 'exam',
        title: 'Final exam',
        date: DateTime(2026, 11, 9),
      );
      final note = Note(
        id: 'exam-note',
        title: 'Exam schedule',
        blocks: [
          NoteBlock(
            id: 'calendar',
            kind: BlockKind.calendar,
            calendar: const NoteCalendar.empty().saveEntry(entry),
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          reminderServiceProvider.overrideWithValue(reminders),
          preferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(notesProvider.notifier).load();
      await container.read(notesProvider.notifier).put(note);
      await t.pumpWidget(
        UncontrolledProviderScope(container: container, child: const NexaApp()),
      );
      await t.pumpAndSettle();

      reminders.opened = (owner: 'guest', note: note.id);
      reminders.onOpened!();
      await t.pumpAndSettle();
      expect(t.widget<NoteEditor>(find.byType(NoteEditor)).noteId, note.id);
      await t.tap(find.byTooltip('Note options'));
      await t.pumpAndSettle();
      await t.tap(find.text('Reminders'));
      await t.pumpAndSettle();
      final sheet = find.byType(LibrarySheetFrame);
      Finder scheduled(String title) =>
          find.descendant(of: sheet, matching: find.text(title));
      expect(t.getSize(sheet).height, lessThan(160));
      expect(scheduled('No reminders scheduled'), findsOneWidget);
      expect(scheduled('Final exam'), findsNothing);
      await t.tap(find.byTooltip('Add reminder'));
      await t.pumpAndSettle();
      expect(find.text('Final exam'), findsWidgets);
      await t.tap(find.text('This note'));
      await t.pumpAndSettle();
      reminders.allow = false;
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(reminders.records, isEmpty);
      expect(
        find.textContaining('Allow Scribefold notifications'),
        findsOneWidget,
      );
      reminders.allow = true;
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(reminders.records['']!.when, DateTime(2026, 11, 7, 11));
      expect(reminders.notificationText[''], {
        'title': 'Exam schedule',
        'body': 'Note reminder',
      });

      expect(scheduled('This note'), findsOneWidget);
      expect(scheduled('Final exam'), findsNothing);
      await t.tap(find.byTooltip('Add reminder'));
      await t.pumpAndSettle();
      expect(find.text('Set reminder'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(
        reminders.records['calendar/exam']!.when,
        DateTime(2026, 11, 9, 9),
      );
      expect(reminders.notificationText['calendar/exam'], {
        'title': 'Final exam',
        'body': 'Exam schedule · Calendar · Nov 9, 2026',
      });
      expect(scheduled('Final exam'), findsOneWidget);
      expect(t.getSize(sheet).height, lessThan(230));
      await t.tap(scheduled('Final exam'));
      await t.pumpAndSettle();
      expect(find.text('Edit reminder'), findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
      reminders.records.remove('calendar/exam');
      reminders.onSchedulesChanged!();
      await t.pumpAndSettle();

      expect(scheduled('Final exam'), findsNothing);
      await t.tap(find.byTooltip('Add reminder'));
      await t.pumpAndSettle();
      expect(find.text('Set reminder'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Remove'), findsNothing);
      expect(reminders.records.keys, ['']);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'reminder cleanup cancels deleted notes and removed calendar items',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ReminderService.channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ReminderService.channel, null),
      );
      final service = _AndroidReminderFixture();
      final entry = CalendarEntry(
        id: 'exam',
        title: 'Final exam',
        date: DateTime(2026, 12, 10),
      );
      final note = Note(
        id: 'exam-note',
        blocks: [
          NoteBlock(
            id: 'calendar',
            kind: BlockKind.calendar,
            calendar: const NoteCalendar.empty().saveEntry(entry),
          ),
        ],
      );
      await service.reconcile('owner', note, note.copyWith(blocks: []));
      await service.reconcile('owner', note, note.copyWith(isDeleted: true));
      expect(calls.map((call) => call.method), ['prune', 'prune']);
      expect(calls.first.arguments, {
        'owner': 'owner',
        'note': note.id,
        'keep': <String>[],
      });
      expect(calls.last.arguments, {'owner': 'owner', 'note': note.id});
    },
  );
}

class _AndroidReminderFixture extends ReminderService {
  @override
  bool get available => true;
}
