import 'dart:io';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/note_image.dart';
import 'image_importer.dart';

final imageActionsProvider = Provider<ImageActions>(
  (ref) => const ImageActions(),
);

/// Export only a verified private copy. The account guard is checked after file
/// I/O and immediately before opening a share sheet or destination picker.
class ImageActions {
  const ImageActions();
  Future<void> _verify(File file, NoteImage image) async {
    final bytes = await file.readAsBytes();
    if (bytes.length != image.byteLength ||
        sha256.convert(bytes).toString() != image.id) {
      throw const FormatException('Image is incomplete or damaged.');
    }
  }

  String name(NoteImage image) => 'Nexa-Image-${image.id.substring(0, 12)}.jpg';
  Future<void> share(
    File file,
    NoteImage image,
    Rect origin,
    bool Function() available,
  ) async {
    await _verify(file, image);
    if (!available()) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/jpeg')],
        fileNameOverrides: [name(image)],
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<bool> save(
    File file,
    NoteImage image,
    bool Function() available,
  ) async {
    await _verify(file, image);
    if (!available()) return false;
    return await ImageImporter.channel.invokeMethod<bool>('saveImage', {
          'source': file.path,
          'name': name(image),
        }) ??
        false;
  }
}
