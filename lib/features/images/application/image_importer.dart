import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/note_image.dart';

final imageImporterProvider = Provider<ImageImporter>(
  (ref) => const ImageImporter(),
);

class ImportedImage {
  final NoteImage image;
  final Uint8List bytes;
  const ImportedImage(this.image, this.bytes);
}

enum ImageSource { gallery, googlePhotos, files }

class ImageImporter {
  static const channel = MethodChannel('com.scribefold.notes/images');
  const ImageImporter();
  Future<ImportedImage?> pick({
    ImageSource source = ImageSource.gallery,
  }) async {
    final raw = await channel.invokeMapMethod<String, dynamic>('pickImage', {
      'source': source.name,
    });
    if (raw == null) return null;
    final bytes = raw['bytes'];
    if (bytes is! Uint8List) {
      throw const FormatException('Image could not be read.');
    }
    final image = NoteImage.fromJson({
      'id': sha256.convert(bytes).toString(),
      'width': raw['width'],
      'height': raw['height'],
      'byteLength': bytes.length,
    });
    return ImportedImage(image, bytes);
  }
}
