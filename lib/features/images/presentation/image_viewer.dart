import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/motion.dart';
import '../../notes/application/notes_controller.dart';
import '../../notes/presentation/editor_pill_surface.dart';
import '../application/image_actions.dart';
import '../../security/application/vault_manager.dart';
import '../application/image_loader.dart';
import '../domain/note_image.dart';

Future<void> showNoteImageViewer(
  BuildContext context,
  String noteId,
  NoteImage image,
) {
  final container = ProviderScope.containerOf(context);
  final owner = container.read(notesProvider.notifier).owner;
  final theme = Theme.of(context);
  return Navigator.of(context).push<void>(
    PageRouteBuilder(
      settings: const RouteSettings(name: 'note-image-viewer'),
      transitionDuration: NexaMotion.duration(
        context,
        const Duration(milliseconds: 220),
      ),
      reverseTransitionDuration: NexaMotion.duration(context, NexaMotion.quick),
      pageBuilder: (_, _, _) => Theme(
        data: theme,
        child: ImageViewer(
          request: (owner: owner, noteId: noteId, image: image),
        ),
      ),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(
            begin: .985,
            end: 1.0,
          ).animate(animation.drive(CurveTween(curve: NexaMotion.curve))),
          child: child,
        ),
      ),
    ),
  );
}

class ImageViewer extends ConsumerStatefulWidget {
  final ImageRequest request;
  const ImageViewer({super.key, required this.request});
  @override
  ConsumerState<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends ConsumerState<ImageViewer>
    with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final zoomAnimation = AnimationController(
    vsync: this,
    duration: NexaMotion.quick,
  );
  Animation<Matrix4>? zoomTween;
  Offset doubleTapPoint = Offset.zero;
  Size viewport = Size.zero;
  String? busy, message;
  Timer? messageTimer;
  bool get available =>
      mounted &&
      ref.read(notesProvider.notifier).owner == widget.request.owner &&
      (!ref
              .read(notesProvider)
              .any((n) => n.id == widget.request.noteId && n.isLocked) ||
          ref
                  .read(vaultManagerProvider)
                  .session(widget.request.owner, widget.request.noteId) !=
              null) &&
      ref
          .read(notesProvider)
          .any((n) => n.id == widget.request.noteId && !n.isPurged);
  @override
  void initState() {
    super.initState();
    zoomAnimation.addListener(() {
      if (zoomTween != null) transform.value = zoomTween!.value;
    });
  }

  @override
  void dispose() {
    messageTimer?.cancel();
    zoomAnimation.dispose();
    transform.dispose();
    super.dispose();
  }

  void _animate(Matrix4 target) {
    zoomAnimation.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      transform.value = target;
      return;
    }
    zoomTween = Matrix4Tween(
      begin: transform.value.clone(),
      end: target,
    ).animate(zoomAnimation.drive(CurveTween(curve: NexaMotion.curve)));
    zoomAnimation.forward(from: 0);
  }

  void _zoom(double scale, [Offset? point]) {
    scale = scale.clamp(1, 5);
    if (scale == 1) {
      _animate(Matrix4.identity());
      return;
    }
    final focal = point ?? viewport.center(Offset.zero);
    final scene = transform.toScene(focal);
    // Clamp programmatic zoom to the same viewport bounds as pinch/pan.
    final x = (focal.dx - scene.dx * scale).clamp(
      viewport.width * (1 - scale),
      0.0,
    );
    final y = (focal.dy - scene.dy * scale).clamp(
      viewport.height * (1 - scale),
      0.0,
    );
    _animate(
      Matrix4.identity()
        ..translateByDouble(x, y, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  void _feedback(String text) {
    messageTimer?.cancel();
    setState(() => message = text);
    messageTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => message = null);
    });
  }

  Future<void> _export(File file, bool save) async {
    final session = ref
        .read(vaultManagerProvider)
        .session(widget.request.owner, widget.request.noteId);
    if (session == null) {
      await _exportFile(file, save);
    } else {
      await session.external(() => _exportFile(file, save));
    }
  }

  Future<void> _exportFile(File file, bool save) async {
    if (busy != null || !available) return;
    setState(() {
      busy = save ? 'save' : 'share';
      message = null;
    });
    try {
      final actions = ref.read(imageActionsProvider);
      if (save) {
        final saved = await actions.save(
          file,
          widget.request.image,
          () => available,
        );
        if (available && saved) _feedback('Image saved');
      } else {
        final box = context.findRenderObject() as RenderBox;
        await actions.share(
          file,
          widget.request.image,
          box.localToGlobal(Offset.zero) & box.size,
          () => available,
        );
      }
    } catch (_) {
      if (available) {
        _feedback(
          save
              ? 'Could not save image. Try again.'
              : 'Could not share image. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    final session = ref
        .watch(vaultManagerProvider)
        .session(widget.request.owner, widget.request.noteId);
    if (ref.read(notesProvider.notifier).owner != widget.request.owner ||
        !notes.any((n) => n.id == widget.request.noteId && !n.isPurged) ||
        (notes.any((n) => n.id == widget.request.noteId && n.isLocked) &&
            session == null)) {
      final route = ModalRoute.of(context), navigator = Navigator.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route?.isActive == true) navigator.removeRoute(route!);
      });
      return const SizedBox.shrink();
    }
    final loaded = ref.watch(noteImageFileProvider(widget.request));
    final file = loaded.asData?.value;
    final colors = Theme.of(context).colorScheme;
    Widget progress() => const SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    Widget missing() => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 36,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            const Text(
              'Image unavailable',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'This image is not available on this device. Connect and retry, or replace it in the note.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () =>
                  ref.invalidate(noteImageFileProvider(widget.request)),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry image'),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close image',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Image',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Share image',
            onPressed: file == null || busy != null
                ? null
                : () => _export(file, false),
            icon: busy == 'share'
                ? progress()
                : const Icon(Icons.ios_share_rounded, size: 22),
          ),
          IconButton(
            tooltip: 'Save a copy',
            onPressed: file == null || busy != null
                ? null
                : () => _export(file, true),
            icon: busy == 'save'
                ? progress()
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          if (viewport != size) {
            // A rotation should fit again rather than retaining an off-screen crop.
            final wasLaidOut = !viewport.isEmpty;
            viewport = size;
            if (wasLaidOut) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _animate(Matrix4.identity());
              });
            }
          }
          return Stack(
            children: [
              Positioned.fill(
                child: loaded.when(
                  loading: () => Center(child: progress()),
                  error: (_, _) => missing(),
                  data: (file) => file == null
                      ? missing()
                      : GestureDetector(
                          onDoubleTapDown: (details) =>
                              doubleTapPoint = details.localPosition,
                          onDoubleTap: () => _zoom(
                            transform.value.getMaxScaleOnAxis() > 1.05
                                ? 1
                                : 2.5,
                            doubleTapPoint,
                          ),
                          child: InteractiveViewer(
                            key: const ValueKey('image-zoom-view'),
                            transformationController: transform,
                            minScale: 1,
                            maxScale: 5,
                            onInteractionStart: (_) => zoomAnimation.stop(),
                            child: SizedBox.expand(
                              child: Image.file(
                                file,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                                semanticLabel: 'Full-screen note image',
                                errorBuilder: (_, _, _) => missing(),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              if (file != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                message!,
                                key: const ValueKey('image-viewer-feedback'),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: EditorPillSurface(
                            child: ValueListenableBuilder<Matrix4>(
                              valueListenable: transform,
                              builder: (context, value, _) {
                                final scale = value.getMaxScaleOnAxis();
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Zoom out',
                                      onPressed: scale <= 1.01
                                          ? null
                                          : () => _zoom(scale / 1.5),
                                      icon: const Icon(Icons.remove_rounded),
                                    ),
                                    TextButton(
                                      onPressed: () => _zoom(1),
                                      child: Semantics(
                                        label: 'Reset image zoom',
                                        child: Text(
                                          '${(scale * 100).round()}%',
                                          key: const ValueKey(
                                            'image-zoom-percent',
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Zoom in',
                                      onPressed: scale >= 4.99
                                          ? null
                                          : () => _zoom(scale * 1.5),
                                      icon: const Icon(Icons.add_rounded),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
