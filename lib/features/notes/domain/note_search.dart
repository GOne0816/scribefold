import 'document_find.dart';
import 'note.dart';
import 'search_query.dart';

class NoteSearchHit {
  final Note note;
  final int score;
  final String excerpt;
  final String? matchedLabel;
  final HomeSearchLine? line;
  const NoteSearchHit(
    this.note,
    this.score,
    this.excerpt,
    this.matchedLabel, {
    this.line,
  });
}

class _Entry {
  final Note note;
  final String title, rawBody;
  late final String body;
  late final DocumentFindIndex document = DocumentFindIndex(note);
  final List<String> labels;
  _Entry(this.note)
    : title = foldSearchText(note.isLocked ? note.displayTitle : note.title),
      rawBody = note.isLocked ? '' : note.preview,
      labels = note.isLocked ? [] : note.labels.map(foldSearchText).toList() {
    body = foldSearchText(rawBody);
  }
  int? score(SearchQuery query) {
    if (query.isEmpty) return 0;
    var score = 0;
    for (final term in query.terms) {
      final inTitle = title.contains(term),
          inLabel = labels.any((l) => l.contains(term)),
          inBody = body.contains(term);
      if (!inTitle && !inLabel && !inBody) return null;
      score += (inTitle ? 90 : 0) + (inLabel ? 50 : 0) + (inBody ? 10 : 0);
    }
    if (title == query.phrase) {
      score += 1000;
    } else if (title.startsWith(query.phrase)) {
      score += 400;
    }
    return score;
  }
}

/// Cache normalized fields across keystrokes, without persisting search terms or
/// introducing another cloud index. Removed/account-switched notes are evicted.
class NoteSearchIndex {
  final _entries = <String, _Entry>{};
  void clear() => _entries.clear();
  void update(Iterable<Note> notes) {
    final ids = <String>{};
    for (final note in notes) {
      if (note.isPurged) continue;
      ids.add(note.id);
      if (!identical(_entries[note.id]?.note, note)) {
        _entries[note.id] = _Entry(note);
      }
    }
    _entries.removeWhere((id, _) => !ids.contains(id));
  }

  List<NoteSearchHit> find(Iterable<Note> candidates, SearchQuery query) {
    final ranked = <(Note, _Entry, int)>[];
    for (final note in candidates) {
      final entry = _entries[note.id];
      if (entry == null || note.isPurged) continue;
      final score = entry.score(query);
      if (score != null) ranked.add((note, entry, score));
    }
    ranked.sort((a, b) {
      final relevance = b.$3.compareTo(a.$3);
      if (relevance != 0) return relevance;
      final recency = b.$1.updatedAt.compareTo(a.$1.updatedAt);
      return recency != 0 ? recency : a.$1.id.compareTo(b.$1.id);
    });
    return ranked.map((hit) {
      final (note, entry, score) = hit;
      final matchingLabel = (note.isLocked ? <String>[] : note.labels)
          .where((l) => query.terms.any(foldSearchText(l).contains))
          .firstOrNull;
      final line = !note.isLocked && query.terms.any(entry.body.contains)
          ? entry.document.homeLine(query)
          : null;
      return NoteSearchHit(
        note,
        score,
        line?.excerpt ?? searchExcerpt(entry.rawBody, entry.body, query),
        matchingLabel,
        line: line,
      );
    }).toList();
  }
}
