/// Search stays on the device. Folding changes case, typography and whitespace,
/// while keeping Hindi/other scripts and punctuation meaningful.
String _foldCharacter(String value) => switch (value) {
  '“' || '”' => '"',
  '‘' || '’' => "'",
  '–' || '—' => '-',
  _ => value.toLowerCase(),
};
final _space = RegExp(r'\s', unicode: true);
final _spaces = RegExp(r'\s+', unicode: true);
final _typography = RegExp('[“”‘’–—]');
final _nonSpaceWhitespace = RegExp(r'[^\S ]');
final _spaceRuns = RegExp(' {2,}');
String foldSearchText(String text) => text
    .toLowerCase()
    .replaceAllMapped(_typography, (match) => _foldCharacter(match[0]!))
    .replaceAll(_nonSpaceWhitespace, ' ')
    .replaceAll(_spaceRuns, ' ')
    .trim();

class SearchRange {
  final int start, end;
  const SearchRange(this.start, this.end);
}

class SearchQuery {
  final List<String> terms;
  SearchQuery(String input)
    : terms = List.unmodifiable({
        for (final part in RegExp(
          r'"([^"]*)"?|(\S+)',
        ).allMatches(input.replaceAll('“', '"').replaceAll('”', '"')))
          if (foldSearchText(part[1] ?? part[2]!).isNotEmpty)
            foldSearchText(part[1] ?? part[2]!),
      });
  bool get isEmpty => terms.isEmpty;
  String get phrase => terms.join(' ');
  bool matches(Iterable<String> fields) {
    final folded = fields.map(foldSearchText).toList();
    return terms.every((term) => folded.any((field) => field.contains(term)));
  }

  /// Ranges refer to original UTF-16 positions, including after collapsed spaces
  /// or Unicode case expansions. Only the short rendered text needs a map.
  List<SearchRange> highlights(String text) {
    if (isEmpty || text.isEmpty) return [];
    final folded = StringBuffer(), starts = <int>[], ends = <int>[];
    var offset = 0, previousSpace = false;
    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      final end = offset + character.length;
      final whitespace = _space.hasMatch(character);
      if (whitespace && previousSpace) {
        if (ends.isNotEmpty) ends[ends.length - 1] = end;
      } else {
        final value = whitespace ? ' ' : _foldCharacter(character);
        folded.write(value);
        for (var i = 0; i < value.length; i++) {
          starts.add(offset);
          ends.add(end);
        }
      }
      previousSpace = whitespace;
      offset = end;
    }
    final normalized = folded.toString();
    final ranges = <SearchRange>[];
    for (final term in terms) {
      var at = normalized.indexOf(term), count = 0;
      while (at >= 0 && count++ < 100) {
        ranges.add(SearchRange(starts[at], ends[at + term.length - 1]));
        at = normalized.indexOf(term, at + term.length);
      }
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final merged = <SearchRange>[];
    for (final range in ranges) {
      if (merged.isNotEmpty && range.start <= merged.last.end) {
        final last = merged.removeLast();
        merged.add(
          SearchRange(last.start, range.end > last.end ? range.end : last.end),
        );
      } else {
        merged.add(range);
      }
    }
    return merged;
  }
}

/// Find a contextual body excerpt without allocating a source-position array for
/// an entire large note. Mapping is a linear scan only for matching results.
String searchExcerpt(
  String text,
  String folded,
  SearchQuery query, {
  int length = 220,
}) {
  if (text.isEmpty) return '';
  // Choose a window containing the most query terms, rather than letting a
  // common word at the top hide a more useful match deep in the note.
  var match = 0, bestCoverage = -1;
  for (final term in query.terms) {
    var at = folded.indexOf(term), attempts = 0;
    while (at >= 0 && attempts++ < 16) {
      final start = (at - 32).clamp(0, folded.length);
      final end = (start + length).clamp(0, folded.length);
      final window = folded.substring(start, end);
      final coverage = query.terms.where(window.contains).length;
      if (coverage > bestCoverage || (coverage == bestCoverage && at < match)) {
        bestCoverage = coverage;
        match = at;
      }
      at = folded.indexOf(term, at + term.length);
    }
  }
  var source = 0, normalized = 0;
  var previousSpace = true;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (normalized >= match) break;
    final whitespace = _space.hasMatch(char);
    if (!whitespace || !previousSpace) {
      normalized += whitespace ? 1 : _foldCharacter(char).length;
    }
    previousSpace = whitespace;
    source += char.length;
  }
  var start = (source - 32).clamp(0, text.length);
  var end = (start + length).clamp(0, text.length);
  // Prefer word boundaries, then protect surrogate pairs for long unbroken text.
  if (start > 0) {
    final space = text.indexOf(_space, start);
    if (space >= start && space < source && space - start < 24) {
      start = space + 1;
    }
  }
  if (end < text.length) {
    final space = text.lastIndexOf(_space, end);
    if (space > source && end - space < 24) end = space;
  }
  bool low(int unit) => unit >= 0xdc00 && unit <= 0xdfff;
  if (start > 0 && start < text.length && low(text.codeUnitAt(start))) start--;
  if (end > 0 && end < text.length && low(text.codeUnitAt(end))) end++;
  final excerpt = text.substring(start, end).replaceAll(_spaces, ' ').trim();
  return '${start > 0 ? '…' : ''}$excerpt${end < text.length ? '…' : ''}';
}

/// Literal in-document search uses the same Unicode/whitespace folding as Home,
/// but treats the entire input as one phrase, including quotes and punctuation.
List<SearchRange> literalSearchRanges(
  String text,
  String input, {
  int limit = 1001,
}) {
  final term = foldSearchText(input);
  if (term.isEmpty || text.isEmpty || limit <= 0) return const [];
  final folded = StringBuffer(), starts = <int>[], ends = <int>[];
  var offset = 0, previousSpace = false;
  for (final rune in text.runes) {
    final character = String.fromCharCode(rune);
    final end = offset + character.length;
    final whitespace = _space.hasMatch(character);
    if (whitespace && previousSpace) {
      ends[ends.length - 1] = end;
    } else {
      final value = whitespace ? ' ' : _foldCharacter(character);
      folded.write(value);
      for (var i = 0; i < value.length; i++) {
        starts.add(offset);
        ends.add(end);
      }
    }
    previousSpace = whitespace;
    offset = end;
  }
  final normalized = folded.toString();
  final ranges = <SearchRange>[];
  var at = normalized.indexOf(term);
  while (at >= 0 && ranges.length < limit) {
    ranges.add(SearchRange(starts[at], ends[at + term.length - 1]));
    at = normalized.indexOf(term, at + term.length);
  }
  return ranges;
}
