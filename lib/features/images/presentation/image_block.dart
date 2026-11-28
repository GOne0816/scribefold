import 'package:flutter/material.dart';

import '../../notes/domain/note.dart';
import '../../notes/presentation/block_drag_listener.dart';
import 'note_image_view.dart';
import 'image_viewer.dart';

class ImageBlock extends StatelessWidget {
  final String noteId;
  final NoteBlock block;
  final int index;
  final bool busy, isLast;
  final VoidCallback? onPick, onSelect;
  const ImageBlock({
    super.key,
    required this.noteId,
    required this.block,
    this.index = 0,
    this.busy = false,
    this.isLast = false,
    this.onPick,
    this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final image = block.image;
    Widget content = image == null
        ? Material(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: busy ? null : onPick,
              child: SizedBox(
                height: 144,
                width: double.infinity,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    busy
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 30,
                            color: colors.primary,
                          ),
                    const SizedBox(height: 10),
                    Text(
                      busy ? 'Adding image…' : 'Tap to add an image',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          )
        : Stack(
            children: [
              GestureDetector(
                onTap: busy
                    ? null
                    : () {
                        onSelect?.call();
                        showNoteImageViewer(context, noteId, image);
                      },
                child: NoteImageView(noteId: noteId, image: image),
              ),
              if (onPick != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Opacity(
                    opacity: .55,
                    child: SizedBox.square(
                      dimension: 48,
                      child: IconButton(
                        tooltip: 'Replace image',
                        onPressed: busy ? null : onPick,
                        icon: const Icon(
                          Icons.image_outlined,
                          size: 15,
                          color: Colors.white,
                          shadows: [
                            Shadow(color: Colors.black87, blurRadius: 3),
                          ],
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(28, 28),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
    if (onSelect != null) {
      content = BlockDragListener(
        index: index,
        enabled: !busy,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onSelect,
          child: content,
        ),
      );
    }
    return Padding(
      key: ValueKey('block-surface-${block.id}'),
      padding: EdgeInsets.only(
        top: 4,
        bottom: 6 + (isLast ? 0 : block.gapAfter.toDouble()),
      ),
      child: content,
    );
  }
}
