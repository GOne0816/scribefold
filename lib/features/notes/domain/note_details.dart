import 'package:uuid/uuid.dart';

/// Stable row identities keep focus and copy feedback attached to their value
/// when a preceding row is added, removed or restored through Undo.
class DetailEntry {
  final String id, label, value;
  DetailEntry({String? id, this.label = '', this.value = ''})
    : id = id ?? const Uuid().v4();
  bool get isEmpty => label.trim().isEmpty && value.trim().isEmpty;
  DetailEntry copyWith({String? label, String? value}) => DetailEntry(
    id: id,
    label: label ?? this.label,
    value: value ?? this.value,
  );
  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'value': value};
  factory DetailEntry.fromJson(Map<String, dynamic> json) => DetailEntry(
    id: json['id'] as String?,
    label: json['label'] as String? ?? '',
    value: json['value'] as String? ?? '',
  );
}

/// Generic label/value fields, deliberately separate from password-specific
/// Login Details. Values remain strings, including leading zeros and spaces.
class NoteDetails {
  static const maxRows = 100;
  final String name;
  String get displayName => name.trim().isEmpty ? 'Details' : name;
  final List<DetailEntry> rows;
  NoteDetails({this.name = '', List<DetailEntry>? rows})
    : rows = List.unmodifiable(rows ?? [DetailEntry()]) {
    if (this.rows.isEmpty || this.rows.length > maxRows) {
      throw const FormatException('Invalid details row count.');
    }
    if (this.rows.map((r) => r.id).toSet().length != this.rows.length) {
      throw const FormatException('Duplicate details row.');
    }
  }
  bool get isEmpty => name.trim().isEmpty && rows.every((r) => r.isEmpty);
  String get text => [
    if (name.trim().isNotEmpty) name,
    ...rows
        .where((r) => !r.isEmpty)
        .map((r) => r.label.isEmpty ? r.value : '${r.label}: ${r.value}'),
  ].join('\n');
  NoteDetails copyWith({String? name, List<DetailEntry>? rows}) =>
      NoteDetails(name: name ?? this.name, rows: rows ?? this.rows);
  NoteDetails replace(DetailEntry row) =>
      copyWith(rows: [for (final old in rows) old.id == row.id ? row : old]);
  NoteDetails add() =>
      rows.length == maxRows ? this : copyWith(rows: [...rows, DetailEntry()]);
  NoteDetails remove(String id) => rows.length == 1
      ? this
      : copyWith(rows: rows.where((r) => r.id != id).toList());
  Map<String, dynamic> toJson() => {
    // Omit the default to preserve pre-name version-history fingerprints.
    if (name.isNotEmpty) 'name': name,
    'rows': [for (final row in rows) row.toJson()],
  };
  factory NoteDetails.fromJson(Map<String, dynamic> json) => NoteDetails(
    name: json['name'] as String? ?? '',
    rows: (json['rows'] as List)
        .map((r) => DetailEntry.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList(),
  );

  /// Explicit conversion only: accept every nonempty line or reject the whole
  /// conversion, so mixed prose is never silently discarded. Split once; URLs
  /// and values containing colons remain intact.
  static NoteDetails? fromLabelledText(String text) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty || lines.length > maxRows) return null;
    final rows = <DetailEntry>[];
    for (final line in lines) {
      final at = line.indexOf(RegExp('[:：]'));
      if (at <= 0 || line.substring(0, at).trim().isEmpty) return null;
      final label = line.substring(0, at).trim();
      // A bare URL is content, not a labelled field.
      if (line.substring(at + 1).startsWith('//')) return null;
      rows.add(DetailEntry(label: label, value: line.substring(at + 1).trim()));
    }
    return NoteDetails(rows: rows);
  }
}
