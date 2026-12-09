import 'package:clock/clock.dart';

import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'search_query.dart';
import 'login_details.dart';
import 'note_table.dart';
import 'note_details.dart';
import 'note_calendar.dart';
import '../../security/domain/sealed_note.dart';
import '../../images/domain/note_image.dart';

const uuid = Uuid();

enum BlockKind {
  paragraph,
  heading1,
  heading2,
  heading3,
  bullet,
  numbered,
  checklist,
  quote,
  code,
  divider,
  callout,
  login,
  image,
  table,
  details,
  calculation,
  calendar;

  int? get headingLevel => switch (this) {
    heading1 => 1,
    heading2 => 2,
    heading3 => 3,
    _ => null,
  };
}

enum TileSize { auto, small, wide, tall, large }

/// Each block holds a portable Quill delta, not editor-specific widget state.
class NoteBlock {
  final String id;
  final BlockKind kind;
  final List<dynamic> delta;
  final bool checked;
  final int depth, gapAfter;
  final LoginDetails? login;
  final NoteImage? image;
  final NoteTable? table;
  final NoteDetails? details;
  final NoteCalendar? calendar;
  NoteBlock({
    String? id,
    this.kind = BlockKind.paragraph,
    List<dynamic>? delta,
    this.checked = false,
    this.depth = 0,
    this.gapAfter = 0,
    LoginDetails? login,
    NoteImage? image,
    NoteTable? table,
    NoteDetails? details,
    NoteCalendar? calendar,
  }) : id = id ?? uuid.v4(),
       calendar = kind == BlockKind.calendar
           ? (calendar ?? const NoteCalendar.empty())
           : null,
       details = kind == BlockKind.details ? (details ?? NoteDetails()) : null,
       table = kind == BlockKind.table ? (table ?? NoteTable()) : null,
       image = kind == BlockKind.image ? image : null,
       login = kind == BlockKind.login ? (login ?? const LoginDetails()) : null,
       delta =
           delta ??
           [
             {'insert': '\n'},
           ];
  factory NoteBlock.text(
    String text, {
    BlockKind kind = BlockKind.paragraph,
    bool checked = false,
    int depth = 0,
    int gapAfter = 0,
  }) => NoteBlock(
    kind: kind,
    checked: checked,
    depth: depth,
    gapAfter: gapAfter,
    delta: [
      {'insert': '$text\n'},
    ],
  );
  String get text => kind == BlockKind.calendar
      ? [
          calendar!.title,
          calendar!.summary,
          ...calendar!.entries.map((item) => item.title),
          ...calendar!.repeatItems.map((item) => item.title),
        ].join(' · ')
      : kind == BlockKind.details
      ? details!.text
      : kind == BlockKind.table
      ? table!.text
      : kind == BlockKind.image
      ? 'Image'
      : kind == BlockKind.login
      ? login!.preview
      : delta
            .map((op) => op['insert'] is String ? op['insert'] as String : '')
            .join()
            .trimRight();

  /// Copy the actual content, removing only Quill's required terminal newline.
  /// Code indentation, intentional blank lines and trailing spaces stay intact.
  String get copyText {
    if (kind == BlockKind.calendar) {
      return [
        calendar!.title,
        ...calendar!.days,
        for (final item in calendar!.entries)
          [
            item.title,
            if (item.date != null) calendarDateKey(item.date!),
            if (item.end != null) calendarDateKey(item.end!),
            if (item.goalDays != null)
              '${item.studyDates.length}/${item.goalDays} planned days',
            if (item.goalMinutes != null)
              '${item.loggedMinutes}/${item.goalMinutes} minutes',
          ].join(' · '),
        for (final repeat in calendar!.repeats) repeat.title,
      ].join(', ');
    }
    if (kind == BlockKind.details) return details!.text;
    if (kind == BlockKind.login) return login!.preview;
    if (kind == BlockKind.image) return 'Image';
    if (kind == BlockKind.table) return table!.text;
    final raw = delta
        .map((op) => op['insert'] is String ? op['insert'] as String : '')
        .join();
    return raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw;
  }

  NoteBlock copyWith({
    BlockKind? kind,
    List<dynamic>? delta,
    bool? checked,
    int? depth,
    int? gapAfter,
    LoginDetails? login,
    NoteImage? image,
    NoteTable? table,
    NoteDetails? details,
    NoteCalendar? calendar,
  }) => NoteBlock(
    id: id,
    kind: kind ?? this.kind,
    delta: delta ?? this.delta,
    checked: checked ?? this.checked,
    depth: depth ?? this.depth,
    gapAfter: gapAfter ?? this.gapAfter,
    login: login ?? this.login,
    image: image ?? this.image,
    table: table ?? this.table,
    details: details ?? this.details,
    calendar: calendar ?? this.calendar,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind == BlockKind.calendar ? BlockKind.details.name : kind.name,
    'delta': delta,
    'checked': checked,
    'depth': depth,
    'gapAfter': gapAfter,
    if (kind == BlockKind.table) 'table': table!.toJson(),
    if (kind == BlockKind.details) 'details': details!.toJson(),
    if (kind == BlockKind.calendar) 'details': calendar!.toDetails().toJson(),
    if (kind == BlockKind.login) 'login': login!.toJson(),
    if (kind == BlockKind.image && image != null) 'image': image!.toJson(),
  };
  factory NoteBlock.fromJson(Map<String, dynamic> json) {
    final kind = BlockKind.values.byName(json['kind'] as String);
    final details = json['details'] is Map
        ? NoteDetails.fromJson(
            Map<String, dynamic>.from(json['details'] as Map),
          )
        : null;
    final calendar = kind == BlockKind.details && details != null
        ? NoteCalendar.fromDetails(details)
        : null;
    return NoteBlock(
      id: json['id'] as String,
      kind: calendar == null ? kind : BlockKind.calendar,
      calendar: calendar,
      delta: List<dynamic>.from(json['delta'] as List),
      checked: json['checked'] == true,
      depth: ((json['depth'] as num?)?.toInt() ?? 0).clamp(0, 6),
      gapAfter: ((json['gapAfter'] as num?)?.toInt() ?? 0).clamp(0, 480),
      details: details,
      table: json['table'] is Map
          ? NoteTable.fromJson(Map<String, dynamic>.from(json['table'] as Map))
          : null,
      image: json['image'] is Map
          ? NoteImage.fromJson(Map<String, dynamic>.from(json['image'] as Map))
          : null,
      login: json['login'] is Map
          ? LoginDetails.fromJson(
              Map<String, dynamic>.from(json['login'] as Map),
            )
          : null,
    );
  }
}

class Note {
  final String id, title, color;
  final List<NoteBlock> blocks;
  final SealedNote? sealed;
  final String? unlockProof;
  bool get isLocked => sealed != null;
  Iterable<NoteImage> get images => isLocked
      ? sealed!.images
      : blocks.where((b) => b.image != null).map((b) => b.image!);
  final List<String> labels;
  final bool isPinned, isArchived, isDeleted, isPurged;
  final TileSize tileSize;
  final int createdAt, updatedAt;
  final int? deletedAt;
  Note({
    String? id,
    this.title = '',
    this.sealed,
    this.unlockProof,
    List<NoteBlock>? blocks,
    this.labels = const [],
    this.color = 'violet',
    this.isPinned = false,
    this.isArchived = false,
    this.isDeleted = false,
    this.isPurged = false,
    this.tileSize = TileSize.auto,
    int? createdAt,
    int? updatedAt,
    this.deletedAt,
  }) : id = id ?? uuid.v4(),
       blocks = blocks ?? [NoteBlock()],
       createdAt = createdAt ?? clock.now().millisecondsSinceEpoch,
       updatedAt = updatedAt ?? clock.now().millisecondsSinceEpoch;

  /// Title/body whitespace and empty formatting scaffolds are not written notes.
  /// Embedded content counts even when it has no plain-text preview.
  bool get isEmpty =>
      !isLocked &&
      title.trim().isEmpty &&
      blocks.every(
        (block) => block.kind == BlockKind.calendar
            ? false
            : block.kind == BlockKind.details
            ? block.details!.isEmpty
            : block.kind == BlockKind.table
            ? block.table!.isEmpty
            : block.kind == BlockKind.image
            ? block.image == null
            : block.kind == BlockKind.login
            ? block.login!.isEmpty
            : block.delta.every((op) {
                final insert = op['insert'];
                return insert == null ||
                    (insert is String && insert.trim().isEmpty);
              }),
      );
  String get preview => isLocked
      ? ''
      : blocks
            .where((b) => b.kind != BlockKind.divider)
            .map((b) => b.text)
            .join('\n');
  String get displayTitle => isLocked
      ? sealed!.label ?? 'Locked note'
      : title.trim().isEmpty
      ? 'Untitled note'
      : title;
  bool get hasCardTitle {
    if (isDeleted) return true;
    if (!isLocked) return title.trim().isNotEmpty;
    final name = sealed!.label?.trim();
    // Older builds saved this placeholder as the public name of an empty title.
    return name != null && name.isNotEmpty && name != 'Untitled note';
  }

  int get taskCount =>
      isLocked ? 0 : blocks.where((b) => b.kind == BlockKind.checklist).length;
  int get completedTasks => isLocked
      ? 0
      : blocks.where((b) => b.kind == BlockKind.checklist && b.checked).length;
  bool matches(String query) =>
      SearchQuery(query)
          .matches(isLocked ? [displayTitle] : [title, preview, ...labels]);
  int? trashExpiryAt(int retentionDays) {
    final deleted = deletedAt;
    if (!isDeleted || isPurged || deleted == null) return null;
    return deleted + Duration(days: retentionDays).inMilliseconds;
  }

  int? trashDaysRemaining(int now, int retentionDays) {
    final expiry = trashExpiryAt(retentionDays);
    if (expiry == null) return null;
    final remaining = expiry - now;
    const day = Duration.millisecondsPerDay;
    return remaining <= 0 ? 0 : (remaining + day - 1) ~/ day;
  }

  bool expiredAt(int now, {int retentionDays = 30}) {
    final expiry = trashExpiryAt(retentionDays);
    return expiry != null && now >= expiry;
  }

  Note copyWith({
    String? title,
    SealedNote? sealed,
    String? unlockProof,
    bool removeLock = false,
    List<NoteBlock>? blocks,
    List<String>? labels,
    String? color,
    bool? isPinned,
    bool? isArchived,
    bool? isDeleted,
    bool? isPurged,
    TileSize? tileSize,
    int? updatedAt,
    int? deletedAt,
  }) => Note(
    id: id,
    title: title ?? this.title,
    sealed: removeLock ? null : sealed ?? this.sealed,
    unlockProof: unlockProof ?? this.unlockProof,
    blocks: blocks ?? this.blocks,
    labels: labels ?? this.labels,
    color: color ?? this.color,
    isPinned: isPinned ?? this.isPinned,
    isArchived: isArchived ?? this.isArchived,
    isDeleted: isDeleted ?? this.isDeleted,
    isPurged: isPurged ?? this.isPurged,
    tileSize: tileSize ?? this.tileSize,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': isLocked ? '' : title,
    'blocks': isLocked
        ? [
            {
              'id': 'encrypted',
              'kind': 'encrypted',
              'delta': [
                {'insert': '\n'},
              ],
              'sealed': sealed!.toJson(),
            },
          ]
        : [
            for (var i = 0; i < blocks.length; i++)
              {
                ...blocks[i].toJson(),
                if (i == 0 && unlockProof != null) 'unlockProof': unlockProof,
              },
          ],
    'labels': isLocked ? <String>[] : labels,
    'color': color,
    'isPinned': isPinned,
    'isArchived': isArchived,
    'isDeleted': isDeleted,
    'isPurged': isPurged,
    'tileSize': tileSize.name,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
  };
  factory Note.fromJson(Map<String, dynamic> j) {
    final envelope = _sealed(j);
    return Note(
      id: j['id'] as String,
      title: envelope != null ? '' : j['title'] as String? ?? '',
      sealed: envelope,
      unlockProof: envelope == null && (j['blocks'] as List).isNotEmpty
          ? (j['blocks'][0] as Map)['unlockProof'] as String?
          : null,
      blocks: envelope != null
          ? []
          : (j['blocks'] as List)
                .map(
                  (b) =>
                      NoteBlock.fromJson(Map<String, dynamic>.from(b as Map)),
                )
                .toList(),
      labels: envelope != null
          ? const []
          : List<String>.from(j['labels'] as List? ?? []),
      color: j['color'] as String? ?? 'violet',
      isPinned: j['isPinned'] == true,
      isArchived: j['isArchived'] == true,
      isDeleted: j['isDeleted'] == true,
      isPurged: j['isPurged'] == true,
      tileSize: TileSize.values.byName(j['tileSize'] as String? ?? 'auto'),
      createdAt: (j['createdAt'] as num).toInt(),
      updatedAt: (j['updatedAt'] as num).toInt(),
      deletedAt: (j['deletedAt'] as num?)?.toInt(),
    );
  }
}

SealedNote? _sealed(Map<String, dynamic> j) {
  final blocks = j['blocks'] as List;
  if (blocks.isNotEmpty &&
      blocks.first is Map &&
      blocks.first['kind'] == 'encrypted') {
    if (blocks.length != 1) {
      throw const FormatException('Invalid encrypted note.');
    }
    return SealedNote.fromJson(
      Map<String, dynamic>.from(blocks.first['sealed'] as Map),
    );
  }
  return null;
}

/// A deterministic tie break makes equal-timestamp convergence independent of arrival order.
Note newest(Note a, Note b) {
  if (a.isPurged != b.isPurged) {
    final purged = a.isPurged ? a : b;
    final other = a.isPurged ? b : a;
    // Permanent deletion dominates a later stale restore. Advance its timestamp
    // so reconciliation also satisfies the server's monotonic-write rule.
    return purged.updatedAt >= other.updatedAt
        ? purged
        : purged.copyWith(updatedAt: other.updatedAt + 1);
  }
  if (a.isLocked != b.isLocked) {
    final locked = a.isLocked ? a : b, plain = a.isLocked ? b : a;
    if (plain.unlockProof != locked.sealed!.salt) {
      return locked.updatedAt >= plain.updatedAt
          ? locked
          : locked.copyWith(updatedAt: plain.updatedAt + 1);
    }
  }
  if (a.updatedAt != b.updatedAt) return a.updatedAt > b.updatedAt ? a : b;
  return jsonEncode(_canonical(a.toJson()))
              .compareTo(jsonEncode(_canonical(b.toJson()))) >=
          0
      ? a
      : b;
}

dynamic _canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonical(value[key])};
  }
  if (value is List) return value.map(_canonical).toList();
  return value;
}
