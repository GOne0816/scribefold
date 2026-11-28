import 'note.dart';
import 'search_query.dart';

const findTitleField = '@title';
String findCellField(String blockId, String cellId) => '$blockId/$cellId';
String findLoginField(String blockId, bool account) =>
    '$blockId/${account ? 'account' : 'platform'}';

String findDetailsNameField(String blockId) => '$blockId/@name';
String findDetailsField(String blockId, String rowId, bool value) =>
    '$blockId/$rowId/${value ? 'value' : 'label'}';

enum FindFieldKind { title, text, table, login, details }

class DocumentFindMatch {
  final String fieldId;
  final String? blockId, cellId;
  final FindFieldKind kind;
  final SearchRange range;
  const DocumentFindMatch(
    this.fieldId,
    this.blockId,
    this.cellId,
    this.kind,
    this.range,
  );
  bool sameLocation(DocumentFindMatch other) =>
      fieldId == other.fieldId &&
      range.start == other.range.start &&
      range.end == other.range.end;
}

class DocumentFindResult {
  static const maxMatches = 1000;
  final List<DocumentFindMatch> matches;
  final bool truncated;
  late final Map<String, List<DocumentFindMatch>> byField = {};
  DocumentFindResult(List<DocumentFindMatch> matches, {this.truncated = false})
    : matches = List.unmodifiable(matches) {
    for (final match in matches) {
      (byField[match.fieldId] ??= []).add(match);
    }
  }
}

/// Transient local index. Field identity and original UTF-16 ranges make results
/// navigable without inserting decoration characters or changing a saved Delta.
class DocumentFindIndex {
  final List<
    ({String id, String? block, String? cell, FindFieldKind kind, String text})
  >
  _fields;
  DocumentFindIndex(Note note)
    : _fields = [
        (
          id: findTitleField,
          block: null,
          cell: null,
          kind: FindFieldKind.title,
          text: note.title,
        ),
        for (final b in note.blocks)
          if (b.kind == BlockKind.table)
            for (var r = 0; r < b.table!.rowCount; r++)
              for (var c = 0; c < b.table!.columnCount; c++)
                (
                  id: findCellField(b.id, b.table!.rows[r][c].id),
                  block: b.id,
                  cell: b.table!.rows[r][c].id,
                  kind: FindFieldKind.table,
                  text: b.table!.displayTextAt(r, c),
                )
          else if (b.kind == BlockKind.details) ...[
            (
              id: findDetailsNameField(b.id),
              block: b.id,
              cell: null,
              kind: FindFieldKind.details,
              text: b.details!.name,
            ),
            for (final row in b.details!.rows)
              for (final value in [false, true])
                (
                  id: findDetailsField(b.id, row.id, value),
                  block: b.id,
                  cell: row.id,
                  kind: FindFieldKind.details,
                  text: value ? row.value : row.label,
                ),
          ] else if (b.kind == BlockKind.login) ...[
            (
              id: findLoginField(b.id, false),
              block: b.id,
              cell: null,
              kind: FindFieldKind.login,
              text: b.login!.platform,
            ),
            (
              id: findLoginField(b.id, true),
              block: b.id,
              cell: null,
              kind: FindFieldKind.login,
              text: b.login!.account,
            ),
          ] else if (b.kind != BlockKind.image && b.kind != BlockKind.divider)
            (
              id: b.id,
              block: b.id,
              cell: null,
              kind: FindFieldKind.text,
              text: b.copyText,
            ),
      ];
  DocumentFindResult find(String input) {
    if (foldSearchText(input).isEmpty) return DocumentFindResult(const []);
    final matches = <DocumentFindMatch>[];
    for (final f in _fields) {
      for (final range in literalSearchRanges(
        f.text,
        input,
        limit: DocumentFindResult.maxMatches + 1 - matches.length,
      )) {
        if (matches.length == DocumentFindResult.maxMatches) {
          return DocumentFindResult(matches, truncated: true);
        }
        matches.add(DocumentFindMatch(f.id, f.block, f.cell, f.kind, range));
      }
    }
    return DocumentFindResult(matches);
  }
}
