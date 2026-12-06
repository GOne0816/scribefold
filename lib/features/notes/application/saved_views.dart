import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class SavedView {
  SavedView({
    String? id,
    this.name = '',
    required this.folder,
    required this.query,
    required this.pinned,
    required this.tasks,
    required Iterable<String> labels,
  }) : id = id ?? const Uuid().v4(),
       labels = Set.unmodifiable(labels);

  final String id, name, folder, query;
  final bool pinned, tasks;
  final Set<String> labels;
  static const folders = {'Notes', 'Archive', 'Locked', 'Trash'};

  SavedView named(String name, {bool newId = false}) => SavedView(
    id: newId ? null : id,
    name: name,
    folder: folder,
    query: query,
    pinned: pinned,
    tasks: tasks,
    labels: labels,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'folder': folder,
    'query': query,
    'pinned': pinned,
    'tasks': tasks,
    'labels': labels.toList(),
  };

  static SavedView? read(Object? raw) {
    if (raw is! Map ||
        raw['id'] is! String ||
        raw['name'] is! String ||
        !folders.contains(raw['folder'])) {
      return null;
    }
    return SavedView(
      id: raw['id'] as String,
      name: raw['name'] as String,
      folder: raw['folder'] as String,
      query: raw['query'] as String? ?? '',
      pinned: raw['pinned'] == true,
      tasks: raw['tasks'] == true && raw['folder'] != 'Locked',
      labels: (raw['labels'] as List? ?? []).whereType<String>(),
    );
  }
}

class SavedViews {
  const SavedViews(this.preferences, this.owner);
  final SharedPreferences preferences;
  final String owner;
  String get _key => 'saved_views/${Uri.encodeComponent(owner)}';

  List<SavedView> read() {
    try {
      final decoded = jsonDecode(preferences.getString(_key) ?? '[]') as List;
      return decoded.map(SavedView.read).whereType<SavedView>().toList();
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  Future<void> write(List<SavedView> views) async {
    if (!await preferences.setString(
      _key,
      jsonEncode(views.map((v) => v.toJson()).toList()),
    )) {
      throw StateError('Saved views could not be written.');
    }
  }
}
