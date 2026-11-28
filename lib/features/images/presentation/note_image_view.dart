import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/application/notes_controller.dart';
import '../application/image_loader.dart';
import '../domain/note_image.dart';

/// Exact aspect ratio reserves space before disk/network completion. Decode at
/// display resolution so thumbnails don't retain full-size image textures.
class NoteImageView extends ConsumerWidget {
  final String noteId;
  final NoteImage image;
  final bool thumbnail;
  const NoteImageView({
    super.key,
    required this.noteId,
    required this.image,
    this.thumbnail = false,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(
      notesProvider.select((_) => ref.read(notesProvider.notifier).owner),
    );
    final request = (owner: owner, noteId: noteId, image: image);
    final loaded = ref.watch(noteImageFileProvider(request));
    final colors = Theme.of(context).colorScheme;
    Widget placeholder({bool loading = false}) => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: loading
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.primary,
                ),
              )
            : IconButton(
                tooltip: 'Retry image',
                icon: const Icon(Icons.image_outlined),
                onPressed: () => ref.invalidate(noteImageFileProvider(request)),
              ),
      ),
    );
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final decodeWidth =
            (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(1, image.width);
        return loaded.when(
          data: (File? file) => file == null
              ? placeholder()
              : Image.file(
                  file,
                  key: ValueKey('image-${image.id}'),
                  width: double.infinity,
                  height: double.infinity,
                  cacheWidth: decodeWidth,
                  fit: thumbnail ? BoxFit.cover : BoxFit.contain,
                  filterQuality: FilterQuality.low,
                  gaplessPlayback: true,
                  semanticLabel: 'Note image',
                  errorBuilder: (_, _, _) => placeholder(),
                ),
          loading: () => placeholder(loading: true),
          error: (_, _) => placeholder(),
        );
      },
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: thumbnail
          ? SizedBox(height: 120, width: double.infinity, child: content)
          : AspectRatio(aspectRatio: image.aspectRatio, child: content),
    );
  }
}
