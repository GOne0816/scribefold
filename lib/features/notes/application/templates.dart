import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notes_controller.dart';
import '../domain/note_template.dart';

final templatesProvider = FutureProvider.autoDispose
    .family<List<NoteTemplate>, String>(
      (ref, owner) => ref.watch(localStoreProvider).readTemplates(owner),
    );
