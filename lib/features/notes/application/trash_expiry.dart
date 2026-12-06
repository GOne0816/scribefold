import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../settings/preferences.dart';
import 'notes_controller.dart';

final trashClockProvider = StateProvider<int>(
  (ref) => clock.now().millisecondsSinceEpoch,
);

/// One wake-up for the earliest countdown change or expiry across Trash.
final nextTrashWakeProvider = Provider.autoDispose<int?>((ref) {
  final now = ref.watch(trashClockProvider);
  final retention = ref.watch(trashRetentionProvider);
  return ref.watch(
    notesProvider.select((notes) {
      int? earliest;
      for (final note in notes) {
        final expiry = note.trashExpiryAt(retention);
        if (expiry == null) continue;
        if (expiry <= now) return now;
        final fullDays = (expiry - now - 1) ~/ Duration.millisecondsPerDay;
        final nextChange = expiry - fullDays * Duration.millisecondsPerDay;
        if (earliest == null || nextChange < earliest) earliest = nextChange;
      }
      return earliest;
    }),
  );
});
