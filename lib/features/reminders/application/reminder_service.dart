import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../notes/domain/note.dart';
import '../domain/note_reminder.dart';

final reminderServiceProvider = Provider<ReminderService>(
  (_) => const ReminderService(),
);
final reminderRevisionProvider = StateProvider<int>((_) => 0);

class ReminderService {
  const ReminderService();
  static const channel = MethodChannel('com.scribefold.notes/reminders');
  bool get available => Platform.isAndroid;

  void listen(
    void Function()? onOpened, {
    void Function()? onSchedulesChanged,
  }) {
    if (!available) return;
    channel.setMethodCallHandler(
      onOpened == null && onSchedulesChanged == null
          ? null
          : (call) async {
              if (call.method == 'changed') onOpened?.call();
              if (call.method == 'schedulesChanged') onSchedulesChanged?.call();
            },
    );
  }

  Future<({String owner, String note})?> takeOpened() async {
    final result = await channel.invokeMapMethod<String, String>('takeOpened');
    return result == null
        ? null
        : (owner: result['owner']!, note: result['note']!);
  }

  Future<bool> permission() async =>
      await channel.invokeMethod<bool>('permission') ?? false;

  Map<String, Object> _scope(String owner, String note) => {
    'owner': owner,
    'note': note,
  };

  Future<List<NoteReminder>> list(String owner, String note) async {
    final result =
        await channel.invokeListMethod<Object?>('list', _scope(owner, note)) ??
        [];
    return result
        .map((raw) => NoteReminder.fromMap(raw as Map<Object?, Object?>))
        .toList();
  }

  Future<void> save(
    String owner,
    String note,
    String item,
    DateTime when, {
    Map<String, String> text = const {},
  }) => channel.invokeMethod<void>('save', {
    ..._scope(owner, note),
    'item': item,
    'whenMs': when.millisecondsSinceEpoch,
    ...text,
  });

  Future<void> cancel(String owner, String note, String item) => channel
      .invokeMethod<void>('cancel', {..._scope(owner, note), 'item': item});

  Future<List<String>> scheduledNotes(String owner) async =>
      await channel.invokeListMethod<String>('scheduledNotes', {
        'owner': owner,
      }) ??
      [];

  bool textChanged(Note before, Note after) {
    if (before.isLocked != after.isLocked) return true;
    if (after.isLocked) return false;
    if (before.title != after.title) return true;
    if (identical(before.blocks, after.blocks)) return false;
    return !listEquals(
      calendarReminderTargets(before)
          .map((target) => target.description)
          .toList(),
      calendarReminderTargets(after)
          .map((target) => target.description)
          .toList(),
    );
  }

  Future<void> refreshText(String owner, Note note) =>
      channel.invokeMethod<void>('describe', {
        ..._scope(owner, note.id),
        'redact': note.isLocked,
        if (!note.isLocked)
          'text': {
            for (final target in [
              ReminderTarget.note,
              ...calendarReminderTargets(note),
            ])
              target.id: target.notificationText(note),
          },
      });

  Future<void> reconcile(String owner, Note? before, Note after) async {
    if (!available) return;
    if (after.isDeleted || after.isPurged) {
      await channel.invokeMethod<void>('prune', _scope(owner, after.id));
      return;
    }
    if (before != null &&
        !after.isLocked &&
        before.blocks.any((block) => block.calendar != null)) {
      final keep = calendarReminderTargets(after)
          .map((target) => target.id)
          .toSet();
      if (calendarReminderTargets(before)
          .any((target) => !keep.contains(target.id))) {
        await channel.invokeMethod<void>('prune', {
          ..._scope(owner, after.id),
          'keep': keep.toList(),
        });
      }
    }
  }
}
