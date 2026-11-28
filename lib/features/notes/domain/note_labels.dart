import 'note.dart';

List<String> knownNoteLabels(Iterable<Note> notes) =>
    (notes
        .where((n) => !n.isDeleted && !n.isPurged && !n.isLocked)
        .expand((n) => n.labels)
        .toSet()
        .toList()
      ..sort());

/// Only touched labels change in a multi-note batch. Mixed/untouched labels and
/// labels arriving from sync while the picker is open stay on their own notes.
class LabelEdits {
  final Map<String, bool> changes;
  LabelEdits(Map<String, bool> changes) : changes = Map.unmodifiable(changes);
  bool get isEmpty => changes.isEmpty;
  List<String> apply(List<String> labels) => {
    ...labels.where((label) => changes[label] != false),
    ...changes.entries.where((e) => e.value).map((e) => e.key),
  }.toList();
}
